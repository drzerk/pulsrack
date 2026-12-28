(function () {
  "use strict";

  const canvas = document.getElementById("pulsrack-3d");
  const themeToggle = document.getElementById("theme-toggle");
  const themeIcon = document.getElementById("theme-icon");
  const themeLabel = document.getElementById("theme-label");
  const audioToggle = document.getElementById("audio-toggle");
  const screenButtons = Array.from(document.querySelectorAll(".screen-switcher .chip"));
  const seqGrid = document.getElementById("seq-grid");
  const seqPlayBtn = document.getElementById("seq-play");
  const bpmSlider = document.getElementById("bpm-slider");
  const bpmValue = document.getElementById("bpm-value");
  const galleryCards = Array.from(document.querySelectorAll(".gallery-card"));
  const lightbox = document.getElementById("lightbox");
  const lightboxImg = document.getElementById("lightbox-img");
  const lightboxCaption = document.getElementById("lightbox-caption");
  const lightboxClose = document.getElementById("lightbox-close");
  const lightboxBackdrop = document.getElementById("lightbox-backdrop");

  let audioEnabled = true;
  let sceneInitialized = false;

  function initSceneWhenReady() {
    if (sceneInitialized || !canvas) return;
    if (window.PulsrackScene && typeof window.PulsrackScene.init === "function") {
      try {
        window.PulsrackScene.init(canvas);
        window.PulsrackScene.setTheme(document.documentElement.dataset.theme || "dark");
        window.PulsrackScene.setAudioEnabled(audioEnabled);
        sceneInitialized = true;
      } catch (err) {
        console.warn("PulsrackScene konnte nicht initialisiert werden:", err);
      }
    }
  }

  // Wait briefly for ES module scene3d.js to attach window.PulsrackScene
  initSceneWhenReady();
  if (!sceneInitialized) {
    let attempts = 0;
    const poll = setInterval(function () {
      attempts += 1;
      initSceneWhenReady();
      if (sceneInitialized || attempts >= 40) {
        clearInterval(poll);
      }
    }, 100);
  }

  // Theme Toggle (Hell / Dunkel)
  function applyTheme(mode) {
    document.documentElement.dataset.theme = mode;
    if (mode === "light") {
      themeIcon.textContent = "🌙";
      themeLabel.textContent = "Dunkel";
    } else {
      themeIcon.textContent = "☀️";
      themeLabel.textContent = "Hell";
    }
    window.PulsrackScene?.setTheme?.(mode);
  }

  themeToggle?.addEventListener("click", function () {
    const current = document.documentElement.dataset.theme === "light" ? "light" : "dark";
    applyTheme(current === "dark" ? "light" : "dark");
  });

  // Audio Toggle
  audioToggle?.addEventListener("click", function () {
    audioEnabled = !audioEnabled;
    audioToggle.setAttribute("aria-pressed", String(audioEnabled));
    const icon = audioToggle.querySelector(".btn-icon");
    const label = audioToggle.querySelector(".btn-label");
    if (icon) icon.textContent = audioEnabled ? "🔊" : "🔇";
    if (label) label.textContent = audioEnabled ? "Audio an" : "Audio aus";
    window.PulsrackScene?.setAudioEnabled?.(audioEnabled);
  });

  // 3D Screen Switcher
  screenButtons.forEach(function (btn) {
    btn.addEventListener("click", function () {
      screenButtons.forEach(function (b) {
        b.classList.remove("active");
      });
      btn.classList.add("active");
      const url = btn.dataset.screen;
      const viewTarget = btn.dataset.viewTarget;
      if (url) {
        window.PulsrackScene?.setScreenshot?.(url);
      }
      if (viewTarget) {
        window.PulsrackScene?.setView?.(viewTarget);
      }
    });
  });

  // 16-Step Mini-Sequencer (Kick, Snare, Hat)
  const tracks = [
    {
      name: "Kick",
      padIndex: 0,
      steps: [1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 1, 0]
    },
    {
      name: "Snare",
      padIndex: 1,
      steps: [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0]
    },
    {
      name: "Hat",
      padIndex: 5,
      steps: [1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 1]
    }
  ];

  const stepElements = tracks.map(function () {
    return [];
  });

  if (seqGrid) {
    tracks.forEach(function (track, tIndex) {
      const row = document.createElement("div");
      row.className = "seq-row";

      const label = document.createElement("div");
      label.className = "seq-label";
      label.textContent = track.name;
      row.appendChild(label);

      for (let s = 0; s < 16; s += 1) {
        const btn = document.createElement("button");
        btn.type = "button";
        btn.className = "seq-step";
        if (s % 4 === 0) btn.classList.add("beat-start");
        if (track.steps[s]) btn.classList.add("active");
        btn.dataset.track = String(tIndex);
        btn.dataset.step = String(s);
        btn.setAttribute("aria-label", track.name + " Step " + (s + 1));

        btn.addEventListener("click", function () {
          track.steps[s] = track.steps[s] ? 0 : 1;
          btn.classList.toggle("active", Boolean(track.steps[s]));
          if (track.steps[s]) {
            window.PulsrackScene?.triggerPad?.(track.padIndex);
          }
        });

        row.appendChild(btn);
        stepElements[tIndex].push(btn);
      }

      seqGrid.appendChild(row);
    });
  }

  let isPlaying = false;
  let currentStep = 0;
  let seqTimer = null;
  let bpm = 124;

  function clearStepHighlight() {
    stepElements.forEach(function (row) {
      row.forEach(function (el) {
        el.classList.remove("current");
      });
    });
  }

  function tickSequencer() {
    clearStepHighlight();
    tracks.forEach(function (track, tIndex) {
      const el = stepElements[tIndex]?.[currentStep];
      if (el) el.classList.add("current");
      if (track.steps[currentStep]) {
        window.PulsrackScene?.triggerPad?.(track.padIndex);
      }
    });
    currentStep = (currentStep + 1) % 16;
  }

  function startSequencer() {
    if (isPlaying) return;
    isPlaying = true;
    if (seqPlayBtn) seqPlayBtn.textContent = "■ Stop";
    currentStep = 0;
    const stepMs = (60 / bpm / 4) * 1000;
    tickSequencer();
    seqTimer = setInterval(tickSequencer, stepMs);
  }

  function stopSequencer() {
    isPlaying = false;
    if (seqPlayBtn) seqPlayBtn.textContent = "▶ Play";
    if (seqTimer) {
      clearInterval(seqTimer);
      seqTimer = null;
    }
    clearStepHighlight();
  }

  seqPlayBtn?.addEventListener("click", function () {
    if (isPlaying) {
      stopSequencer();
    } else {
      startSequencer();
    }
  });

  bpmSlider?.addEventListener("input", function () {
    bpm = Number(bpmSlider.value) || 124;
    if (bpmValue) bpmValue.textContent = String(bpm);
    if (isPlaying) {
      clearInterval(seqTimer);
      const stepMs = (60 / bpm / 4) * 1000;
      seqTimer = setInterval(tickSequencer, stepMs);
    }
  });

  // Lightbox Modal for Screenshots
  function openLightbox(src, caption) {
    if (!lightbox || !lightboxImg) return;
    lightboxImg.src = src;
    lightboxImg.alt = caption || "Pulsrack Screenshot";
    if (lightboxCaption) lightboxCaption.textContent = caption || "";
    lightbox.classList.add("open");
    lightbox.setAttribute("aria-hidden", "false");
  }

  function closeLightbox() {
    if (!lightbox) return;
    lightbox.classList.remove("open");
    lightbox.setAttribute("aria-hidden", "true");
    if (lightboxImg) lightboxImg.src = "";
  }

  galleryCards.forEach(function (card) {
    card.addEventListener("click", function () {
      openLightbox(card.dataset.src, card.dataset.caption);
    });
  });

  lightboxClose?.addEventListener("click", closeLightbox);
  lightboxBackdrop?.addEventListener("click", closeLightbox);
  document.addEventListener("keydown", function (event) {
    if (event.key === "Escape" && lightbox?.classList.contains("open")) {
      closeLightbox();
    }
  });

  // IntersectionObserver -> Camera choreography via window.PulsrackScene.setView()
  const sections = Array.from(document.querySelectorAll("section[data-view]"));
  if ("IntersectionObserver" in window && sections.length > 0) {
    const observer = new IntersectionObserver(
      function (entries) {
        let bestEntry = null;
        entries.forEach(function (entry) {
          if (entry.isIntersecting) {
            if (!bestEntry || entry.intersectionRatio > bestEntry.intersectionRatio) {
              bestEntry = entry;
            }
          }
        });
        if (bestEntry && bestEntry.target.dataset.view) {
          window.PulsrackScene?.setView?.(bestEntry.target.dataset.view);
        }
      },
      { threshold: [0.3, 0.55] }
    );

    sections.forEach(function (section) {
      observer.observe(section);
    });
  }
})();
