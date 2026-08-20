/* ============================================
   NotchRec — Interactive Features
   Particle system, FAQ accordion, smooth scroll
   ============================================ */

(function () {
  "use strict";

  /* ---- Internationalization (i18n) ---- */
  const i18n = {
    en: {
      "seo.title": "NotchRec — The Native Way to Record Your Screen",
      "seo.description": "Pixel-perfect screen recording with the lightweight power of ScreenCaptureKit. Built for performance, designed for macOS.",
      "nav.features": "Features",
      "nav.faq": "FAQ",
      "nav.download": "Download",
      "hero.badge": "Optimized for macOS Sequoia & Sonoma",
      "hero.title": "The Native Way to Record Your Screen.",
      "hero.subtitle": "Experience pixel-perfect capture with the lightweight power of ScreenCaptureKit. Built for performance, designed for macOS.",
      "hero.cta": "Download for macOS",
      "hero.openSource": "Free & open source (MIT)",
      "features.title": "Native features, zero bloat.",
      "features.subtitle": "NotchRec leverages Apple's latest frameworks to deliver high-quality recordings without taxing your CPU.",
      "features.f1.title": "Flexible Capture",
      "features.f1.desc": "Capture specific windows or precise custom regions with pixel-perfect accuracy.",
      "features.f2.title": "Circular Bubble",
      "features.f2.desc": "Loom-style camera overlay that stays on top. Resize and move it anywhere while recording.",
      "features.f3.title": "Dynamic Island",
      "features.f3.desc": "Live recording status and controls integrated directly into the Dynamic Island on supported Macs.",
      "features.f4.title": "Seamless Save",
      "features.f4.desc": "Instant notifications when your recording is ready. Open directly from the prompt.",
      "features.f5.title": "Hybrid Audio",
      "features.f5.desc": "Record microphone and system audio simultaneously. Perfect for tutorials and demos.",
      "faq.title": "Frequently Asked Questions",
      "faq.q1": "Why restart after launch?",
      "faq.a1": "macOS requires Screen Recording permissions to be enabled in System Settings. For changes to take effect reliably with ScreenCaptureKit, a quick restart ensures the system processes are correctly hooked.",
      "faq.q2": "Supported macOS versions?",
      "faq.a2": "NotchRec supports macOS Ventura (13.0) and later, with full optimizations for macOS Sonoma (14.0) and Sequoia (15.0) to take advantage of the latest ScreenCaptureKit features.",
      "faq.q3": "Where are files saved?",
      "faq.a3": "By default, recordings are saved to your ~/Movies/NotchRec folder. You can change the default output directory in the application settings.",
      "cta.title": "Ready to start recording?",
      "cta.subtitle": "Join thousands of creators who use NotchRec for their daily documentation and tutorials. Experience the native difference.",
      "cta.download": "Download for macOS",
      "cta.docs": "Documentation",
      "cta.support": "Report an Issue",
      "footer.tagline": "© 2026 NotchRec. Designed for macOS.",
      "footer.privacy": "Privacy",
      "footer.terms": "Terms",
      "footer.security": "Security",
      "footer.support": "GitHub",
    },
    zh: {
      "seo.title": "NotchRec — 原生 macOS 屏幕录制工具",
      "seo.description": "基于 ScreenCaptureKit 的像素级屏幕录制，轻量高效，专为 macOS 设计。",
      "nav.features": "功能特性",
      "nav.faq": "常见问题",
      "nav.download": "下载",
      "hero.badge": "为 macOS Sequoia 和 Sonoma 优化",
      "hero.title": "用原生方式录制你的屏幕。",
      "hero.subtitle": "体验 ScreenCaptureKit 带来的像素级精准录制。轻量高效，为 macOS 而生。",
      "hero.cta": "下载 macOS 版",
      "hero.openSource": "免费 & 开源（MIT）",
      "features.title": "原生功能，零臃肿。",
      "features.subtitle": "NotchRec 利用 Apple 最新框架实现高质量录制，不消耗过多 CPU 资源。",
      "features.f1.title": "灵活截取",
      "features.f1.desc": "精准截取指定窗口或自定义区域，像素级准确。",
      "features.f2.title": "圆形摄像头",
      "features.f2.desc": "类似 Loom 的摄像头悬浮窗，录制时可随意调整位置和大小。",
      "features.f3.title": "灵动岛",
      "features.f3.desc": "在支持灵动岛的 Mac 上直接显示录制状态和控制面板。",
      "features.f4.title": "即时保存",
      "features.f4.desc": "录制完成立即通知，一键打开文件位置。",
      "features.f5.title": "混合音频",
      "features.f5.desc": "同时录制麦克风和系统音频，适合教程和演示。",
      "faq.title": "常见问题",
      "faq.q1": "为什么启动后需要重启？",
      "faq.a1": "macOS 需要在系统设置中开启屏幕录制权限。为了让 ScreenCaptureKit 可靠地生效，快速重启可以确保系统进程正确加载。",
      "faq.q2": "支持哪些 macOS 版本？",
      "faq.a2": "NotchRec 支持 macOS Ventura (13.0) 及以上版本，在 Sonoma (14.0) 和 Sequoia (15.0) 上有完整优化。",
      "faq.q3": "文件保存在哪里？",
      "faq.a3": "默认情况下，录制的视频保存在 ~/Movies/NotchRec 文件夹。你可以在应用设置中更改输出目录。",
      "cta.title": "准备好开始录制了吗？",
      "cta.subtitle": "加入成千上万的创作者，用 NotchRec 进行日常录制和教程制作。体验原生的差异。",
      "cta.download": "下载 macOS 版",
      "cta.docs": "使用文档",
      "cta.support": "提 Issue",
      "footer.tagline": "© 2026 NotchRec. 为 macOS 而生。",
      "footer.privacy": "隐私",
      "footer.terms": "条款",
      "footer.security": "安全",
      "footer.support": "GitHub",
    },
  };

  let currentLang = localStorage.getItem("notchrec-lang") || "en";

  function applyLanguage(lang) {
    currentLang = lang;
    localStorage.setItem("notchrec-lang", lang);

    const translations = i18n[lang] || i18n.en;
    document.documentElement.lang = lang === "zh" ? "zh-CN" : "en";

    // Update all data-i18n elements
    document.querySelectorAll("[data-i18n]").forEach((el) => {
      const key = el.getAttribute("data-i18n");
      if (translations[key]) {
        el.textContent = translations[key];
      }
    });

    // Update meta tag content attributes
    document.querySelectorAll("[data-i18n-attr]").forEach((el) => {
      const attr = el.getAttribute("data-i18n-attr");
      const key = el.getAttribute("data-i18n-key");
      if (attr && key && translations[key]) {
        el.setAttribute(attr, translations[key]);
      }
    });

    // Toggle button text
    const toggle = document.getElementById("langToggle");
    if (toggle) {
      toggle.textContent = lang === "zh" ? "EN" : "中文";
    }
  }

  function toggleLanguage() {
    const newLang = currentLang === "en" ? "zh" : "en";
    applyLanguage(newLang);
  }

  // Init language
  applyLanguage(currentLang);

  function setupLangToggle() {
    const toggle = document.getElementById("langToggle");
    if (toggle) {
      toggle.addEventListener("click", toggleLanguage);
    }
  }
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", setupLangToggle);
  } else {
    setupLangToggle();
  }

  /* ---- Particle Canvas System ---- */
  const canvas = document.getElementById("particle-canvas");
  if (canvas) {
    const ctx = canvas.getContext("2d");
    let particles = [];
    let mouse = { x: null, y: null };

    function initCanvas() {
      canvas.width = window.innerWidth;
      canvas.height = window.innerHeight;
    }

    class Particle {
      constructor() {
        this.x = Math.random() * canvas.width;
        this.y = Math.random() * canvas.height;
        this.size = Math.random() * 2.5 + 0.5;
        this.baseX = this.x;
        this.baseY = this.y;
        this.density = Math.random() * 50 + 20;
        this.velocity = Math.random() * 0.4 + 0.1;
        this.angle = Math.random() * Math.PI * 2;

        const colors = [
          "rgba(0, 122, 255, 0.25)",
          "rgba(76, 74, 202, 0.15)",
          "rgba(255, 255, 255, 0.6)",
          "rgba(173, 198, 255, 0.2)",
        ];
        this.color = colors[Math.floor(Math.random() * colors.length)];
      }

      draw() {
        ctx.fillStyle = this.color;
        ctx.beginPath();
        ctx.arc(this.x, this.y, this.size, 0, Math.PI * 2);
        ctx.closePath();
        ctx.fill();
      }

      update() {
        this.baseX += Math.cos(this.angle) * this.velocity * 0.15;
        this.baseY += Math.sin(this.angle) * this.velocity * 0.15;

        let dx = mouse.x - this.x;
        let dy = mouse.y - this.y;
        let distance = Math.sqrt(dx * dx + dy * dy);
        let maxDistance = 250;

        if (distance < maxDistance) {
          let forceDirectionX = dx / distance;
          let forceDirectionY = dy / distance;
          let force = (maxDistance - distance) / maxDistance;
          this.x -= forceDirectionX * force * this.density * 0.6;
          this.y -= forceDirectionY * force * this.density * 0.6;
        } else {
          if (this.x !== this.baseX) this.x -= (this.x - this.baseX) / 40;
          if (this.y !== this.baseY) this.y -= (this.y - this.baseY) / 40;
        }

        if (this.baseX < 0) this.baseX = canvas.width;
        if (this.baseX > canvas.width) this.baseX = 0;
        if (this.baseY < 0) this.baseY = canvas.height;
        if (this.baseY > canvas.height) this.baseY = 0;
      }
    }

    function setupParticles() {
      particles = [];
      let count = Math.max(150, (canvas.width * canvas.height) / 5000);
      count = Math.min(count, 250);
      for (let i = 0; i < count; i++) particles.push(new Particle());
    }

    function animate() {
      ctx.clearRect(0, 0, canvas.width, canvas.height);
      for (let p of particles) { p.draw(); p.update(); }
      requestAnimationFrame(animate);
    }

    window.addEventListener("mousemove", (e) => { mouse.x = e.x; mouse.y = e.y; });
    window.addEventListener("resize", () => { initCanvas(); setupParticles(); });

    initCanvas();
    setupParticles();
    animate();
  }

  /* ---- FAQ Accordion ---- */
  const faqItems = document.querySelectorAll(".faq-item");
  faqItems.forEach((item) => {
    const question = item.querySelector(".faq-question");
    const answer = item.querySelector(".faq-answer");
    const chevron = item.querySelector(".faq-chevron");

    question.addEventListener("click", () => {
      const isOpen = answer.classList.contains("open");
      faqItems.forEach((other) => {
        other.querySelector(".faq-answer").classList.remove("open");
        other.querySelector(".faq-chevron").classList.remove("open");
      });
      if (!isOpen) {
        answer.classList.add("open");
        chevron.classList.add("open");
      }
    });
  });

  /* ---- Smooth Scroll for Nav Links ---- */
  document.querySelectorAll('a[href^="#"]').forEach((anchor) => {
    anchor.addEventListener("click", function (e) {
      const href = this.getAttribute("href");
      if (href === "#") return;
      const target = document.querySelector(href);
      if (target) {
        e.preventDefault();
        const top = target.getBoundingClientRect().top + window.scrollY - 64;
        window.scrollTo({ top, behavior: "smooth" });
      }
    });
  });
})();
