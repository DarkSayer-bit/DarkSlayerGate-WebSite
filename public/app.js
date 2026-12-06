async function checkApiHealth() {
  const badge = document.getElementById("api-status");
  if (!badge) return;

  try {
    const res = await fetch("/api/health");
    const data = await res.json();
    if (res.ok && data.ok) {
      badge.textContent = "API Hono en ligne";
      badge.classList.add("ok");
    } else {
      badge.textContent = "API indisponible";
    }
  } catch {
    badge.textContent = "API hors ligne";
  }
}

function setupContactForm() {
  const form = document.getElementById("contact-form");
  const feedback = document.getElementById("form-feedback");
  if (!form || !feedback) return;

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    feedback.textContent = "Envoi en cours...";
    feedback.className = "feedback";

    const formData = new FormData(form);
    const payload = {
      name: String(formData.get("name") ?? ""),
      email: String(formData.get("email") ?? ""),
      message: String(formData.get("message") ?? ""),
    };

    try {
      const res = await fetch("/api/contact", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(payload),
      });
      const data = await res.json();
      if (res.ok && data.ok) {
        feedback.textContent = data.message;
        feedback.classList.add("ok");
        form.reset();
      } else {
        feedback.textContent = data.error ?? "Erreur lors de l'envoi.";
        feedback.classList.add("err");
      }
    } catch {
      feedback.textContent = "Impossible de joindre le serveur.";
      feedback.classList.add("err");
    }
  });
}

checkApiHealth();
setupContactForm();
