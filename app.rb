require "sinatra"
require "pg"
require "bcrypt"
require "securerandom"
require "time"
require "rack/protection"
require "uri"

set :bind, "0.0.0.0"
set :port, ENV.fetch("PORT", "4567")
set :sessions, true
set :session_secret, ENV.fetch("SESSION_SECRET") { SecureRandom.hex(64) }
set :public_folder, File.join(__dir__, "public")
set :views, File.join(__dir__, "views")
enable :sessions
use Rack::Protection

# Neon provides DATABASE_URL in its dashboard. Keep it private.
DB = PG.connect(ENV.fetch("DATABASE_URL"))

DB.exec(<<~SQL)
  CREATE TABLE IF NOT EXISTS skies (
    id BIGSERIAL PRIMARY KEY,
    owner_name TEXT NOT NULL,
    share_id TEXT NOT NULL UNIQUE,
    code_hash TEXT NOT NULL,
    unlock_at TIMESTAMPTZ NOT NULL,
    created_at TIMESTAMPTZ NOT NULL
  );
  CREATE TABLE IF NOT EXISTS wishes (
    id BIGSERIAL PRIMARY KEY,
    sky_id BIGINT NOT NULL REFERENCES skies(id) ON DELETE CASCADE,
    sender_name TEXT NOT NULL,
    message TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL
  );
  CREATE INDEX IF NOT EXISTS wishes_sky_id_idx ON wishes(sky_id);
SQL

def db_one(sql, *params)
  DB.exec_params(sql, params).first
end

def db_all(sql, *params)
  DB.exec_params(sql, params).to_a
end

def db_run(sql, *params)
  DB.exec_params(sql, params)
end

helpers do
  def h(value)
    Rack::Utils.escape_html(value.to_s)
  end

  def current_sky
    return nil unless session[:sky_id]
    db_one("SELECT * FROM skies WHERE id = $1", session[:sky_id])
  end

  def unlocked?(sky)
    sky && Time.now.utc >= Time.parse(sky["unlock_at"]).utc
  end

  def require_owner!
    halt 403, erb(:error, locals: { message: "Please unlock this private sky first." }) unless current_sky
  end

  def valid_text?(value, max)
    value.is_a?(String) && !value.strip.empty? && value.strip.length <= max
  end
end

# Simple per-process rate limiting. Add a shared limiter before scaling to multiple instances.
RATE_BUCKETS = Hash.new { |hash, key| hash[key] = [] }
def rate_limited?(key, limit: 8, window: 60)
  now = Time.now.to_i
  RATE_BUCKETS[key].reject! { |t| t <= now - window }
  return true if RATE_BUCKETS[key].length >= limit
  RATE_BUCKETS[key] << now
  false
end

before do
  headers "X-Content-Type-Options" => "nosniff",
          "Referrer-Policy" => "strict-origin-when-cross-origin",
          "X-Frame-Options" => "DENY",
          "Permissions-Policy" => "camera=(), microphone=(), geolocation=()"
end

get "/" do
  erb :home
end

post "/skies" do
  halt 429, "Please wait a moment and try again." if rate_limited?("create:#{request.ip}", limit: 4)
  owner = params[:owner_name].to_s.strip
  unlock = params[:unlock_at].to_s
  halt 422, "Please enter a name (maximum 40 characters)." unless valid_text?(owner, 40)
  begin
    unlock_time = Time.parse(unlock).utc
  rescue ArgumentError, TypeError
    halt 422, "Please choose a valid unlock date and time."
  end
  halt 422, "Choose an unlock time in the future." unless unlock_time > Time.now.utc

  share_id = SecureRandom.urlsafe_base64(12)
  secret_code = SecureRandom.alphanumeric(14)
  row = db_one(
    "INSERT INTO skies (owner_name, share_id, code_hash, unlock_at, created_at) VALUES ($1, $2, $3, $4, $5) RETURNING id",
    owner, share_id, BCrypt::Password.create(secret_code), unlock_time, Time.now.utc
  )
  session[:sky_id] = row["id"]
  session[:new_secret_code] = secret_code
  redirect "/created"
end

get "/created" do
  halt 404, "Nothing to show." unless session[:new_secret_code] && current_sky
  erb :created, locals: { sky: current_sky, secret_code: session[:new_secret_code] }
end

post "/unlock" do
  halt 429, "Too many attempts. Please wait and try again." if rate_limited?("unlock:#{request.ip}", limit: 6)
  code = params[:secret_code].to_s.strip
  sky = db_one("SELECT * FROM skies WHERE share_id = $1", params[:share_id].to_s)
  halt 403, "Invalid code or sky link." unless sky && code.length.between?(10, 40) && BCrypt::Password.new(sky["code_hash"]) == code
  session[:sky_id] = sky["id"]
  redirect "/private"
end

get "/sky/:share_id" do
  sky = db_one("SELECT id, owner_name, share_id, unlock_at FROM skies WHERE share_id = $1", params[:share_id])
  halt 404, "This sky could not be found." unless sky
  erb :friend, locals: { sky: sky }
end

post "/sky/:share_id/wishes" do
  halt 429, "Too many wishes from this connection. Please try again later." if rate_limited?("wish:#{request.ip}", limit: 12)
  sky = db_one("SELECT id FROM skies WHERE share_id = $1", params[:share_id])
  halt 404, "This sky could not be found." unless sky
  sender = params[:sender_name].to_s.strip
  message = params[:message].to_s.strip
  halt 422, "Please enter a name (maximum 40 characters)." unless valid_text?(sender, 40)
  halt 422, "Please write a wish (maximum 500 characters)." unless valid_text?(message, 500)
  db_run(
    "INSERT INTO wishes (sky_id, sender_name, message, created_at) VALUES ($1, $2, $3, $4)",
    sky["id"], sender, message, Time.now.utc
  )
  redirect "/sky/#{URI.encode_www_form_component(params[:share_id])}?sent=1"
end

get "/private" do
  require_owner!
  sky = current_sky
  if unlocked?(sky)
    wishes = db_all("SELECT id, sender_name, message, created_at FROM wishes WHERE sky_id = $1 ORDER BY id DESC", sky["id"])
  else
    wishes = []
  end
  erb :private, locals: { sky: sky, wishes: wishes, unlocked: unlocked?(sky) }
end

get "/logout" do
  session.clear
  redirect "/"
end

not_found do
  erb :error, locals: { message: "That page could not be found." }
end

error do
  erb :error, locals: { message: "Something went wrong. Please try again." }
end
