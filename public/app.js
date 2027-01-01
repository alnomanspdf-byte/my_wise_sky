(() => {
  const sky = document.querySelector(".sky");
  if (sky && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
    for (let i=0;i<75;i++) {
      const star=document.createElement("i"); star.className="star";
      star.style.left=Math.random()*100+"%"; star.style.top=Math.random()*100+"%";
      star.style.animationDelay=(Math.random()*4)+"s"; sky.appendChild(star);
    }
    for (let i=0;i<9;i++) {
      const l=document.createElement("i"); l.className="lantern";
      l.style.left=(Math.random()*100)+"%"; l.style.animationDuration=(22+Math.random()*25)+"s";
      l.style.animationDelay=(-Math.random()*35)+"s"; l.style.transform=`scale(${.55+Math.random()*.65})`;
      sky.appendChild(l);
    }
  }
  const countdown=document.querySelector("[data-countdown]");
  if(countdown){
    const target=new Date(countdown.dataset.countdown).getTime();
    const tick=()=>{const left=Math.max(0,target-Date.now());const days=Math.floor(left/86400000),hours=Math.floor(left%86400000/3600000),mins=Math.floor(left%3600000/60000),secs=Math.floor(left%60000/1000);countdown.textContent=`${days}d ${String(hours).padStart(2,"0")}h ${String(mins).padStart(2,"0")}m ${String(secs).padStart(2,"0")}s`;if(left===0)location.reload();};
    tick();setInterval(tick,1000);
  }
  document.querySelectorAll("[data-wish]").forEach(card=>card.addEventListener("click",()=>{const dialog=document.querySelector("#wish-dialog");dialog.querySelector("[data-wish-sender]").textContent=card.dataset.sender;dialog.querySelector("[data-wish-message]").textContent=card.dataset.wish;dialog.showModal();}));
  document.querySelectorAll("[data-copy]").forEach(button=>button.addEventListener("click",async()=>{try{await navigator.clipboard.writeText(button.dataset.copy);button.textContent="Copied!";}catch{button.textContent="Copy unavailable";}}));
})();
