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

  document.querySelectorAll("img.zoomable").forEach((img) => {
    img.setAttribute("tabindex", "0");
    img.setAttribute("role", "button");
    const open = () => {
      big.src = img.currentSrc || img.src;
      big.alt = img.alt;
      dialog.showModal();
    };
    img.addEventListener("click", open);
    img.addEventListener("keydown", (event) => {
      if (event.key === "Enter" || event.key === " ") {
        event.preventDefault();
        open();
      }
    });
  });

  close?.addEventListener("click", () => dialog.close());
  // Un clic en dehors de l'image ferme la visionneuse
  dialog.addEventListener("click", (event) => {
    if (event.target === dialog) dialog.close();
  });
}

function setupYear() {
  const year = document.getElementById("annee");
  if (year) year.textContent = String(new Date().getFullYear());
}

setupMenu();
setupLightbox();
setupYear();
