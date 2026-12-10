// DarkSlayer Gate · petits comportements du site (menu mobile, agrandissement des captures)

function setupMenu() {
  const toggle = document.querySelector(".menu-toggle");
  const menu = document.getElementById("menu");
  if (!toggle || !menu) return;

  const setOpen = (open) => {
    menu.classList.toggle("open", open);
    toggle.setAttribute("aria-expanded", String(open));
  };

  toggle.addEventListener("click", () => {
    setOpen(!menu.classList.contains("open"));
  });

  menu.addEventListener("click", (event) => {
    if (event.target instanceof HTMLAnchorElement) setOpen(false);
  });
}

function setupLightbox() {
  const dialog = document.getElementById("lightbox");
  if (!(dialog instanceof HTMLDialogElement)) return;
  const big = dialog.querySelector("img");
  const close = dialog.querySelector(".lightbox-close");
  const shots = Array.from(document.querySelectorAll("img.zoomable"));
  let current = -1;

  // Agrandit la capture pour remplir l'écran (jusqu'à 1,6 fois sa taille réelle)
  const fit = () => {
    if (!big.naturalWidth) return;
    const scale = Math.min(
      (window.innerWidth * 0.94) / big.naturalWidth,
      (window.innerHeight * 0.9) / big.naturalHeight,
      1.6,
    );
    big.style.width = `${Math.round(big.naturalWidth * scale)}px`;
    big.style.height = `${Math.round(big.naturalHeight * scale)}px`;
  };

  const show = (index) => {
    current = (index + shots.length) % shots.length;
    const img = shots[current];
    big.style.width = "";
    big.style.height = "";
    // Version pleine fenêtre si elle existe, sinon la capture elle-même
    big.src = img.dataset.full || img.currentSrc || img.src;
    big.alt = img.alt;
    if (!dialog.open) dialog.showModal();
    if (big.complete) fit();
  };

  big.addEventListener("load", fit);
  window.addEventListener("resize", () => dialog.open && fit());

  shots.forEach((img, index) => {
    img.setAttribute("tabindex", "0");
    img.setAttribute("role", "button");
    img.addEventListener("click", () => show(index));
    img.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        show(index);
      }
    });
  });

  // Flèches gauche/droite : capture précédente/suivante
  dialog.addEventListener("keydown", (event) => {
    if (event.key === "ArrowRight") show(current + 1);
    if (event.key === "ArrowLeft") show(current - 1);
  });

  close?.addEventListener("click", () => dialog.close());
  // Un clic sur l'image ou en dehors ferme la visionneuse
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog || event.target === big) dialog.close();
  });
}

function setupYear() {
  const year = document.getElementById("annee");
  if (year) year.textContent = String(new Date().getFullYear());
}

setupMenu();
setupLightbox();
setupYear();
