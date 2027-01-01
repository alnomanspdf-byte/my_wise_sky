# My Wish Sky

A Ruby/Sinatra New Year wishes website using PostgreSQL (Neon).

## Local run
1. Install Ruby 3.2+ and Bundler.
2. Create a PostgreSQL database and set `DATABASE_URL`.
3. Set a long random `SESSION_SECRET`.
4. Run `bundle install`.
5. Run `bundle exec rackup --host 127.0.0.1 --port 4567`.
6. Open http://127.0.0.1:4567.

## Deploy on Render
1. Push this project to GitHub.
2. In Render, create a new **Web Service** and connect the repository.
3. Use Ruby runtime, build command `bundle install`, start command `bundle exec rackup -p $PORT -o 0.0.0.0`.
4. Add environment variable `DATABASE_URL` using the **pooled** Neon connection string (keep it secret).
5. Add `SESSION_SECRET` with a long random value (Render can generate one).
6. Deploy and test creating a sky and submitting a wish.

`render.yaml` is included as a deployment blueprint. Review the environment variable settings before deploying.

## Important
- Never commit database URLs, passwords, or `.env` files to GitHub.
- The database is PostgreSQL, so data is not stored on Render's temporary filesystem.
- This starter includes basic input validation and in-process rate limiting, but it has not had a professional security audit. The rate limiter resets on restart and is not shared across multiple instances.
- Keep the owner secret code private; it is displayed once when a sky is created.
