/* ============================================
   VideoLoom — Interactive Features
   Particle system, FAQ accordion, smooth scroll
   ============================================ */

(function () {
  "use strict";

  /* ---- Internationalization (i18n) ---- */
  const i18n = {
    en: {
      "seo.title": "VideoLoom — The Native Way to Record Your Screen",
      "seo.description": "Pixel-perfect screen recording with the lightweight power of ScreenCaptureKit. Built for performance, designed for macOS.",
      "nav.features": "Features",
      "nav.faq": "FAQ",
      "nav.download": "Download",
      "hero.badge": "Optimized for macOS Sequoia & Sonoma",
      "hero.title": "The Native Way to Record Your Screen.",
      "hero.subtitle": "Experience pixel-perfect capture with the lightweight power of ScreenCaptureKit. Built for performance, designed for macOS.",
      "hero.cta": "Download for macOS",
      "hero.pricing": "One-time purchase",
      "hero.trial": "Free trial included",
      "features.title": "Native features, zero bloat.",
      "features.subtitle": "VideoLoom leverages Apple's latest frameworks to deliver high-quality recordings without taxing your CPU.",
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
      "faq.a2": "VideoLoom supports macOS Ventura (13.0) and later, with full optimizations for macOS Sonoma (14.0) and Sequoia (15.0) to take advantage of the latest ScreenCaptureKit features.",
      "faq.q3": "Where are files saved?",
      "faq.a3": "By default, recordings are saved to your ~/Movies/VideoLoom folder. You can change the default output directory in the application settings.",
      "cta.title": "Ready to start recording?",
      "cta.subtitle": "Join thousands of creators who use VideoLoom for their daily documentation and tutorials. Experience the native difference.",
      "cta.download": "Download for macOS",
      "cta.docs": "Documentation",
      "cta.support": "Contact Support",
      "privacy.title": "Privacy Policy",
      "privacy.date": "Last updated: July 15, 2026",
      "privacy.s1h": "1. Information We Collect",
      "privacy.s1p": "VideoLoom is a native macOS screen recording application. We collect the minimum data necessary to provide our service:",
      "privacy.s1l1": "License Activation Data: When you activate a license, we store your license key and device identifier locally on your Mac. This data is transmitted to our licensing server solely to validate your license.",
      "privacy.s1l2": "Payment Information: Payments are processed by our third-party payment processor (Creem). We do not collect or store your credit card details.",
      "privacy.s2h": "2. What We Do NOT Collect",
      "privacy.s2l1": "We do not record, upload, or transmit your screen content.",
      "privacy.s2l2": "We do not access your camera or microphone without your explicit permission.",
      "privacy.s2l3": "We do not collect analytics, telemetry, or usage data.",
      "privacy.s2l4": "We do not use cookies or tracking technologies on our website.",
      "privacy.s3h": "3. How We Use Your Data",
      "privacy.s3p": "Your license activation data is used exclusively for validating your software license and providing license-related support. We never sell, share, or use your data for advertising or marketing purposes.",
      "privacy.s4h": "4. Data Security",
      "privacy.s4p": "VideoLoom runs entirely on your device. Screen recordings are saved directly to your local storage. No recording data is ever uploaded to our servers. License validation uses encrypted communication (HTTPS).",
      "privacy.s5h": "5. Third-Party Services",
      "privacy.s5l1": "Creem: Payment processing.",
      "privacy.s5l2": "GitHub: Software distribution (downloads).",
      "privacy.s6h": "6. Your Rights",
      "privacy.s6p": "You have the right to access, correct, or delete any personal data we hold. Since we collect minimal data, most information is stored locally on your device. Contact us at the email below for any privacy-related requests.",
      "privacy.s7h": "7. Contact Us",
      "privacy.s7p": "For privacy questions or data requests:",
      "terms.title": "Terms of Service",
      "terms.date": "Last updated: July 15, 2026",
      "terms.s1h": "1. Acceptance of Terms",
      "terms.s1p": "By downloading, installing, or using VideoLoom (\"the Software\"), you agree to these Terms of Service. If you do not agree, do not use the Software.",
      "terms.s2h": "2. License",
      "terms.s2p": "VideoLoom is licensed under a perpetual, non-transferable, one-time purchase license. A single license fee of $9.99 USD grants you the right to install and use the Software on up to two (2) personal Mac devices that you own. You may not redistribute, resell, rent, sublicense, reverse engineer, decompile, modify the Software, use it for any illegal purpose, or share your license key with third parties.",
      "terms.s3h": "3. Free Trial",
      "terms.s3p": "The Software includes a free trial period. During the trial, all features are available without restriction. After the trial expires, a valid license must be purchased to continue using the Software.",
      "terms.s4h": "4. Payment and Refunds",
      "terms.s4p": "Payments are processed by Creem. The purchase price is $9.99 USD (one-time). We offer a 14-day money-back guarantee. If you are unsatisfied, contact us within 14 days of purchase for a full refund.",
      "terms.s5h": "5. Disclaimer of Warranties",
      "terms.s5p": "The Software is provided \"as is\" without warranty of any kind. We do not guarantee that the Software will be error-free, uninterrupted, or compatible with all system configurations.",
      "terms.s6h": "6. Limitation of Liability",
      "terms.s6p": "To the maximum extent permitted by law, VideoLoom and its creators shall not be liable for any indirect, incidental, or consequential damages arising from the use or inability to use the Software. Our total liability is limited to the amount you paid for the license ($9.99 USD).",
      "terms.s7h": "7. Updates",
      "terms.s7p": "Your one-time purchase includes free updates for the current major version. We may release paid major version upgrades in the future, at our discretion.",
      "terms.s8h": "8. Contact",
      "terms.s8p": "For questions about these Terms:",
      "footer.tagline": "© 2026 VideoLoom. Designed for macOS.",
      "footer.privacy": "Privacy",
      "footer.terms": "Terms",
      "footer.security": "Security",
      "footer.support": "Support",
    },
    zh: {
      "seo.title": "VideoLoom — 原生 macOS 屏幕录制工具",
      "seo.description": "基于 ScreenCaptureKit 的像素级屏幕录制，轻量高效，专为 macOS 设计。",
      "nav.features": "功能特性",
      "nav.faq": "常见问题",
      "nav.download": "下载",
      "hero.badge": "为 macOS Sequoia 和 Sonoma 优化",
      "hero.title": "用原生方式录制你的屏幕。",
      "hero.subtitle": "体验 ScreenCaptureKit 带来的像素级精准录制。轻量高效，为 macOS 而生。",
      "hero.cta": "下载 macOS 版",
      "hero.pricing": "一次性购买",
      "hero.trial": "包含免费试用",
      "features.title": "原生功能，零臃肿。",
      "features.subtitle": "VideoLoom 利用 Apple 最新框架实现高质量录制，不消耗过多 CPU 资源。",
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
      "faq.a2": "VideoLoom 支持 macOS Ventura (13.0) 及以上版本，在 Sonoma (14.0) 和 Sequoia (15.0) 上有完整优化。",
      "faq.q3": "文件保存在哪里？",
      "faq.a3": "默认情况下，录制的视频保存在 ~/Movies/VideoLoom 文件夹。你可以在应用设置中更改输出目录。",
      "cta.title": "准备好开始录制了吗？",
      "cta.subtitle": "加入成千上万的创作者，用 VideoLoom 进行日常录制和教程制作。体验原生的差异。",
      "cta.download": "下载 macOS 版",
      "cta.docs": "使用文档",
      "cta.support": "联系客服",
      "privacy.title": "隐私政策",
      "privacy.date": "最后更新：2026年7月15日",
      "privacy.s1h": "1. 我们收集的信息",
      "privacy.s1p": "VideoLoom 是一款原生 macOS 屏幕录制应用。我们仅收集提供服务所必需的最少数据：",
      "privacy.s1l1": "许可证激活数据：激活许可证时，我们会将您的许可证密钥和设备标识符存储在本地 Mac 上。此数据仅传输到我们的许可证服务器以验证您的许可证。",
      "privacy.s1l2": "支付信息：付款由我们的第三方支付处理商（Creem）处理。我们不收集或存储您的信用卡信息。",
      "privacy.s2h": "2. 我们不收集的信息",
      "privacy.s2l1": "我们不会录制、上传或传输您的屏幕内容。",
      "privacy.s2l2": "未经您明确许可，我们不会访问您的摄像头或麦克风。",
      "privacy.s2l3": "我们不收集分析数据、遥测数据或使用数据。",
      "privacy.s2l4": "我们不在网站上使用 Cookie 或追踪技术。",
      "privacy.s3h": "3. 我们如何使用您的数据",
      "privacy.s3p": "您的许可证激活数据仅用于验证软件许可证和提供许可证相关的支持服务。我们绝不出售、分享或将您的数据用于广告或营销目的。",
      "privacy.s4h": "4. 数据安全",
      "privacy.s4p": "VideoLoom 完全在您的设备上运行。屏幕录制直接保存到您的本地存储。录制数据绝不会上传到我们的服务器。许可证验证使用加密通信（HTTPS）。",
      "privacy.s5h": "5. 第三方服务",
      "privacy.s5l1": "Creem：支付处理。",
      "privacy.s5l2": "GitHub：软件分发（下载）。",
      "privacy.s6h": "6. 您的权利",
      "privacy.s6p": "您有权访问、更正或删除我们持有的任何个人数据。由于我们收集的数据极少，大部分信息存储在您的本地设备上。如有隐私相关问题，请通过下方邮箱联系我们。",
      "privacy.s7h": "7. 联系我们",
      "privacy.s7p": "隐私问题或数据请求：",
      "terms.title": "服务条款",
      "terms.date": "最后更新：2026年7月15日",
      "terms.s1h": "1. 条款接受",
      "terms.s1p": "下载、安装或使用 VideoLoom（以下简称「本软件」），即表示您同意本服务条款。如果您不同意，请勿使用本软件。",
      "terms.s2h": "2. 许可证",
      "terms.s2p": "VideoLoom 采用永久、不可转让的一次性购买许可。单次许可费用为 $9.99 美元，授予您在最多两 (2) 台个人 Mac 设备上安装和使用本软件的权利。您不得再分发、转售、出租、再许可、逆向工程、反编译、修改本软件，不得将其用于任何非法目的，也不得与第三方共享您的许可证密钥。",
      "terms.s3h": "3. 免费试用",
      "terms.s3p": "本软件包含免费试用期。试用期间所有功能均可无限制使用。试用期满后，必须购买有效许可证才能继续使用本软件。",
      "terms.s4h": "4. 付款与退款",
      "terms.s4p": "付款由 Creem 处理。购买价格为 $9.99 美元（一次性）。我们提供 14 天无理由退款保证。如果不满意，请在购买后 14 天内联系我们以获得全额退款。",
      "terms.s5h": "5. 免责声明",
      "terms.s5p": "本软件按「原样」提供，不附带任何形式的保证。我们不保证本软件无错误、无中断或与所有系统配置兼容。",
      "terms.s6h": "6. 责任限制",
      "terms.s6p": "在法律允许的最大范围内，VideoLoom 及其创建者对因使用或无法使用本软件而产生的任何间接、附带或后果性损害不承担责任。我们的总责任限于您为许可证支付的金额（$9.99 美元）。",
      "terms.s7h": "7. 更新",
      "terms.s7p": "您的一次性购买包含当前主版本的免费更新。我们可能在未来酌情发布付费主版本升级。",
      "terms.s8h": "8. 联系方式",
      "terms.s8p": "对本条款有疑问：",
      "footer.tagline": "© 2026 VideoLoom. 为 macOS 而生。",
      "footer.privacy": "隐私",
      "footer.terms": "条款",
      "footer.security": "安全",
      "footer.support": "支持",
    },
  };

  let currentLang = localStorage.getItem("videoloom-lang") || "en";

  function applyLanguage(lang) {
    currentLang = lang;
    localStorage.setItem("videoloom-lang", lang);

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
