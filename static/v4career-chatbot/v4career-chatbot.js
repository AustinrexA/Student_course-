/* =====================================================================
   V4Career Chatbot  -  predefined (no AI API) FAQ chatbot
   ---------------------------------------------------------------------
   INTEGRATION (2 lines in the portal page, before </body>):
     <link rel="stylesheet" href="/path/v4career-chatbot.css">
     <script src="/path/v4career-chatbot.js"></script>

   OPTIONAL CONFIG (put BEFORE the script tag):
     <script>
       window.V4CAREER_CONFIG = {
         webhookUrl: "https://YOUR-N8N/webhook/xxxx", // n8n Production Webhook URL
         defaultCountryCode: "91",                    // added when a 10-digit number is typed
         autoOpen: false,                             // open the window on page load
         logoUrl: ""                                  // override logo path if needed
       };
     </script>
   Never place API keys / WhatsApp credentials in this file.
   ===================================================================== */
(function () {
  "use strict";

  var CFG = Object.assign({
    webhookUrl: "",
    apiUrl: "/api/chat",            // <- paste n8n Production Webhook URL here (or use V4CAREER_CONFIG)
    defaultCountryCode: "91",
    autoOpen: false,
    foeAlwaysVisible: false,   // false = show "Talk to FOE" only when needed
    logoUrl: ""
  }, window.V4CAREER_CONFIG || {});

  // Work out where this script lives so the logo is found without extra setup.
  var scriptEl = document.currentScript || (function () {
    var s = document.getElementsByTagName("script");
    for (var i = s.length - 1; i >= 0; i--) { if (/v4career-chatbot(\.min)?\.js/.test(s[i].src)) return s[i]; }
    return null;
  })();
  var BASE = scriptEl && scriptEl.src ? scriptEl.src.replace(/[^\/]*$/, "") : "";
  var LOGO = CFG.logoUrl || (BASE + "v4career-triangle-logo.svg");

  /* ------------------------------ FAQ CONTENT ------------------------------ */
  var FAQ = {
    services: { a: "V4Career offers Resume Building, Interview Mock-Up Sessions, Career Programs and Placement Assistance. Please select a service to view further information or request a consultation with our team." },
    resume: { a: "Yes. Our Resume Building service helps you present your skills, education, projects and work experience in a clear, professional format. The V4Career team can provide information about the process, required details and current fees." },
    interview: { a: "Mock interview sessions help you practise interview questions and improve your confidence. Depending on the service, preparation may cover technical and HR interview rounds. Please contact the V4Career team to confirm the current session format." },
    career: { a: "V4Career can guide you on career development options in areas such as Full Stack Development, Python, Java, Data Science, AI, Cloud, Cybersecurity and other IT domains. Please contact the V4Career team to confirm programme availability and the appropriate level." },
    placement: { a: "V4Career provides placement assistance and career guidance. The exact support depends on the selected service and candidate profile. A specific job or placement cannot be guaranteed." },
    fees: { a: "Fees depend on the selected program or service. Please request a consultation with the V4Career team for the latest approved fee details, payment options and applicable offers." },
    duration: { a: "Course duration varies by program and learning level. Please specify your preferred programme or request a consultation with the V4Career team for the current schedule." },
    mode: { a: "The available class mode can vary by program and batch. Please request an FOE call to confirm whether your selected program is currently offered online, offline or in a hybrid format." },
    timings: { a: "Class timings depend on the program and batch. The V4Career team can provide the latest weekday, weekend and daily session timings." },
    batches: { a: "Batch availability changes based on the program and enrolment schedule. Please request a consultation to confirm the next available weekday or weekend batch." },
    recordings: { a: "Recording access depends on the selected program and its delivery policy. Please confirm recording availability and access duration with the V4Career team before registration." },
    certificate: { a: "Certificate eligibility and issuing conditions depend on the selected program. Please contact the V4Career team to confirm the certificate details for your selected programme." },
    payment: { a: "The registration and payment steps depend on the selected service or program. The V4Career team can explain the approved payment methods, registration requirements and subsequent steps." },
    eligibility: { a: "Eligibility depends on the program and level. Freshers and working professionals may have different learning requirements. Please provide your education or experience level, or request a consultation with the V4Career team." },
    support: { a: "Select “Speak with our Team” and provide your name, mobile number and area of interest. A team representative will contact you." }
  };

  /* --------------------------------- ICONS --------------------------------- */
  var S = 'viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"';
  var F = 'viewBox="0 0 24 24" fill="currentColor"';
  var ICON = {
    cap: '<svg ' + F + ' width="28" height="28"><path d="M12 3.5 1.5 9 12 14.5 22.5 9z"/><path d="M5.5 12.2v4.1c0 1.6 3 3.2 6.5 3.2s6.500-1.600 6.500-3.200v-4.100L12 16z"/><rect x="21" y="9.500" width="1.500" height="6" rx=".75"/></svg>',
    briefcase: '<svg ' + F + ' width="28" height="28"><path d="M9 5a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v1h4a2 2 0 0 1 2 2v4.500H3V8a2 2 0 0 1 2-2h4zm2 0v1h2V5z"/><path d="M3 14h7v1.500h4V14h7v4.500a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"/></svg>',
    target: '<svg ' + S + ' width="24" height="24"><circle cx="11" cy="13" r="8"/><circle cx="11" cy="13" r="4.200"/><circle cx="11" cy="13" r="1" fill="currentColor"/><path d="m12 12 8-8M16 4h4v4"/></svg>',
    doc: '<svg ' + S + ' width="23" height="23"><path d="M6 3h8l5 5v13H6z"/><path d="M14 3v5h5M9.500 13h6M9.500 17h6M9.500 9.500H11"/></svg>',
    people: '<svg ' + F + ' width="24" height="24"><circle cx="9" cy="8" r="3.300"/><path d="M2.500 19.500c0-3.700 2.900-6.200 6.500-6.200s6.500 2.500 6.500 6.200z"/><circle cx="17" cy="9" r="2.600"/><path d="M16.400 13.400c3.100.1 5.100 2 5.100 5.300h-4.100c0-2-.4-3.700-1-5.300z"/></svg>',
    coins: '<svg ' + S + ' width="25" height="25"><ellipse cx="12" cy="6" rx="7" ry="3"/><path d="M5 6v4c0 1.700 3.100 3 7 3s7-1.300 7-3V6M5 10v4c0 1.700 3.100 3 7 3s7-1.300 7-3v-4M5 14v4c0 1.700 3.100 3 7 3s7-1.300 7-3v-4"/></svg>',
    phone: '<svg ' + F + ' width="23" height="23"><path d="M6.600 10.800a15.100 15.100 0 0 0 6.600 6.600l2.200-2.200a1 1 0 0 1 1-.25c1.100.37 2.300.57 3.600.57a1 1 0 0 1 1 1V20a1 1 0 0 1-1 1C10.600 21 3 13.400 3 4a1 1 0 0 1 1-1h3.500a1 1 0 0 1 1 1c0 1.250.2 2.450.57 3.570a1 1 0 0 1-.25 1z"/></svg>',
    clip: '<svg ' + S + ' width="23" height="23"><path d="m20.500 11.500-8.200 8.200a5 5 0 0 1-7.100-7.100l8.600-8.600a3.300 3.300 0 0 1 4.700 4.700l-8.600 8.600a1.700 1.700 0 0 1-2.400-2.400l7.900-7.900"/></svg>',
    smile: '<svg ' + S + ' width="24" height="24"><circle cx="12" cy="12" r="9.500"/><path d="M8.300 14.200c.9 1.500 2.200 2.300 3.700 2.300s2.800-.8 3.700-2.300"/><circle cx="9" cy="9.700" r=".6" fill="currentColor"/><circle cx="15" cy="9.700" r=".6" fill="currentColor"/></svg>',
    send: '<svg ' + F + ' width="22" height="22"><path d="M3.400 20.400 20.700 13c.8-.3.8-1.700 0-2L3.400 3.600C2.700 3.300 2 3.900 2 4.600l0 5.200c0 .5.300.9.800 1L15 12l-12.200 1.200c-.5.100-.8.500-.8 1l0 5.200c0 .7.700 1.300 1.400 1z"/></svg>',
    min: '<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2.600" stroke-linecap="round"><path d="M5 12h14"/></svg>',
    close: '<svg viewBox="0 0 24 24" width="22" height="22" fill="none" stroke="currentColor" stroke-width="2.600" stroke-linecap="round"><path d="M5.500 5.500l13 13M18.500 5.500l-13 13"/></svg>',
    chev: '<svg viewBox="6 2 14 20" width="9" height="14" fill="none" stroke="currentColor" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round"><path d="m9 5 7 7-7 7"/></svg>',
    chevBig: '<svg viewBox="6 2 14 20" width="10" height="16" fill="none" stroke="currentColor" stroke-width="2.600" stroke-linecap="round" stroke-linejoin="round"><path d="m9 5 7 7-7 7"/></svg>',
    ticks: '<svg class="v4c-ticks" viewBox="0 0 18 11" fill="none" stroke="currentColor" stroke-width="1.600" stroke-linecap="round" stroke-linejoin="round"><path d="m1 6 3.500 3.500L11 1.500M7 8.500l1 1L16 1.500"/></svg>',
    grid: '<svg ' + S + ' width="22" height="22"><rect x="4" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="13.500" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="4" y="13.500" width="6.500" height="6.500" rx="1.500"/><rect x="13.500" y="13.500" width="6.500" height="6.500" rx="1.500"/></svg>',
    help: '<svg ' + S + ' width="23" height="23"><circle cx="12" cy="12" r="9"/><path d="M9.600 9.500a2.500 2.500 0 1 1 3.500 2.300c-.7.400-1.100.9-1.100 1.700M12 16.800v.2"/></svg>',
    clock: '<svg ' + S + ' width="22" height="22"><circle cx="12" cy="12" r="9"/><path d="M12 7v5.500l3.500 2"/></svg>',
    play: '<svg ' + S + ' width="22" height="22"><circle cx="12" cy="12" r="9"/><path d="m10 8.500 5 3.500-5 3.500z" fill="currentColor"/></svg>',
    check: '<svg ' + S + ' width="22" height="22"><circle cx="12" cy="12" r="9"/><path d="m8 12.300 2.800 2.800L16.200 9.500"/></svg>',
    home: '<svg ' + S + ' width="22" height="22"><path d="M3.500 11 12 3.500l8.500 7.500M5.500 9.500V20h13V9.500"/></svg>',
    trend: '<svg ' + S + ' width="24" height="24"><path d="m3 17 6-6 4 4 8-8M15 7h6v6"/></svg>',
    food: '<svg ' + S + ' width="22" height="22"><path d="M7 3v8M4.500 3v5a2.500 2.500 0 0 0 5 0V3M7 11v10M17 3c-2 1.500-3 4-3 7h3v11"/></svg>',
    bed: '<svg ' + S + ' width="22" height="22"><path d="M3 18V6M3 14h18v4M21 14v-2a3 3 0 0 0-3-3h-7v5"/><circle cx="7" cy="11" r="1.600"/></svg>',
    rupee: '<svg ' + S + ' width="22" height="22"><path d="M7 5h10M7 9h10M7 5c5 0 7 1.800 7 4s-2 4-7 4l7 6"/></svg>',
    laptop: '<svg ' + S + ' width="22" height="22"><rect x="5" y="5" width="14" height="10" rx="1.500"/><path d="M2.500 19h19"/></svg>',
    cert: '<svg ' + S + ' width="22" height="22"><rect x="3.500" y="4.500" width="17" height="12" rx="1.500"/><path d="M8 9h8M8 12.500h4M15 16.500l-.8 4 2-1.200 2 1.200-.8-4"/></svg>'
  };

  var USER_AVATAR =
    '<svg viewBox="0 0 44 44" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">' +
    '<rect width="44" height="44" fill="#D3E5FA"/>' +
    '<path d="M5 44c1.200-9.500 7.500-13.500 17-13.500S37.800 34.500 39 44z" fill="#4C6E96"/>' +
    '<rect x="18.500" y="25.500" width="7" height="7" rx="3" fill="#F0B48A"/>' +
    '<circle cx="14.200" cy="20" r="1.800" fill="#F0B48A"/><circle cx="29.800" cy="20" r="1.800" fill="#F0B48A"/>' +
    '<ellipse cx="22" cy="19.500" rx="8" ry="9" fill="#FBCDA3"/>' +
    '<path d="M13.600 18.500c-1.400-7.500 3-12 9-12 6.300 0 10.200 4.300 8.400 12-.9-3.200-2.700-5.200-4.800-5.800-3.300 1.800-8.200 1.800-12.600 5.800z" fill="#1F2A44"/>' +
    '<circle cx="18.600" cy="20" r="1.050" fill="#1F2A44"/><circle cx="25.400" cy="20" r="1.050" fill="#1F2A44"/>' +
    '<path d="M18.800 24c1.900 2.200 4.500 2.200 6.400 0" fill="none" stroke="#B2552B" stroke-width="1.200" stroke-linecap="round"/>' +
    '</svg>';

  var EMOJIS = ["😊", "👍", "🙏", "😀", "😍", "🎓", "💼", "🚀", "🎯", "👋", "❤️", "🔥"];

  /* ------------------------------ BUILD MARKUP ------------------------------ */
  var root = document.getElementById("v4c-root");
  if (root && root.dataset.initialized === "1") return;
  if (!root) { root = document.createElement("div"); root.id = "v4c-root"; document.body.appendChild(root); }
  root.dataset.initialized = "1";

  root.innerHTML =
    '<button class="v4c-launcher" id="v4c-launcher" type="button" aria-label="Open V4Career Assistant" aria-expanded="false">' +
      '<img src="' + LOGO + '" alt="V4Career"><span class="v4c-live-dot"></span></button>' +
    '<section class="v4c-panel" id="v4c-panel" role="dialog" aria-label="V4Career Assistant" aria-hidden="true">' +
      '<header class="v4c-header">' +
        '<div class="v4c-header-logo"><img src="' + LOGO + '" alt="V4Career"></div>' +
        '<div class="v4c-header-sep"></div>' +
        '<div class="v4c-header-copy"><strong>V4Career Assistant</strong><span><i></i> Online</span></div>' +
        '<button class="v4c-window-btn v4c-min" id="v4c-minimize" type="button" aria-label="Minimize chat">' + ICON.min + '</button>' +
        '<button class="v4c-window-btn" id="v4c-close" type="button" aria-label="Close chat">' + ICON.close + '</button>' +
      '</header>' +
      '<div class="v4c-body">' +
        '<div class="v4c-date-divider"><span>Today</span></div>' +
        '<div class="v4c-messages" id="v4c-messages" aria-live="polite"></div>' +
        '<div class="v4c-input-area">' +
          '<button class="v4c-attach" id="v4c-attach" type="button" aria-label="Attach your resume" title="Attach your resume">' + ICON.clip + '</button>' +
          '<input class="v4c-file" id="v4c-file" type="file" accept=".pdf,.doc,.docx" tabindex="-1" aria-hidden="true">' +
          '<form class="v4c-input-form" id="v4c-input-form" autocomplete="off">' +
            '<input class="v4c-input" id="v4c-input" type="text" placeholder="Enter your question here..." maxlength="300" aria-label="Enter your question">' +
            '<button class="v4c-emoji-btn" id="v4c-emoji-btn" type="button" aria-label="Insert emoji">' + ICON.smile + '</button>' +
          '</form>' +
          '<button class="v4c-send" id="v4c-send" type="button" aria-label="Send">' + ICON.send + '</button>' +
          '<div class="v4c-emoji-pop" id="v4c-emoji-pop"></div>' +
        '</div>' +
      '</div>' +
    '</section>';

  var panel = root.querySelector("#v4c-panel");
  var launcher = root.querySelector("#v4c-launcher");
  var messages = root.querySelector("#v4c-messages");
  var input = root.querySelector("#v4c-input");
  var form = root.querySelector("#v4c-input-form");
  var emojiPop = root.querySelector("#v4c-emoji-pop");
  var fileInput = root.querySelector("#v4c-file");
  var audience = "";
  var session = 0;
  var aiHistory = [];           // increments on reset so stale timers don't write into a new chat
  var journeyState = { audience: "fresher", painPoint: null, stage: "discover", education: null, targetRole: null, skills: [], projects: null, preferences: [] };

  /* -------------------------------- HELPERS -------------------------------- */
  function el(tag, cls, html) { var e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; }
  function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }
  function nowTime() { return new Date().toLocaleTimeString("en-US", { hour: "numeric", minute: "2-digit" }); }
  function scrollBottom() { messages.scrollTop = messages.scrollHeight; }
  function botAvatar() { return '<div class="v4c-avatar bot"><img src="' + LOGO + '" alt=""></div>'; }

  function addMessage(text, who) {
    var row = el("div", "v4c-message " + (who === "user" ? "user" : "bot"));
    var bubble = el("div", "v4c-bubble");
    var body = el("div", "v4c-message-text"); body.textContent = text;
    var time = el("time");
    if (who === "user") {
      time.innerHTML = '<span>' + nowTime() + '</span>' + ICON.ticks;
      bubble.append(body, time);
      row.appendChild(bubble); row.insertAdjacentHTML("beforeend", '<div class="v4c-avatar user">' + USER_AVATAR + '</div>');
    } else {
      time.textContent = nowTime();
      bubble.append(body, time);
      row.insertAdjacentHTML("beforeend", botAvatar()); row.appendChild(bubble);
    }
    messages.appendChild(row); scrollBottom();
  }

  function addWelcome() {
    var row = el("div", "v4c-message bot");
    row.insertAdjacentHTML("beforeend", botAvatar());
    var bubble = el("div", "v4c-bubble");
    bubble.innerHTML = '<div class="v4c-message-text"><strong>👋 Welcome to V4Career.</strong><br>I am your Career Assistant. I can help identify your career-preparation needs and guide you towards relevant support.</div>';
    var time = el("time"); time.textContent = nowTime(); bubble.appendChild(time);
    row.appendChild(bubble); messages.appendChild(row);
  }

  // Bot "typing" bubble, then the real message. Resolves when shown.
  function botSay(text, delay) {
    var my = session;
    return new Promise(function (resolve) {
      var row = el("div", "v4c-message bot");
      row.insertAdjacentHTML("beforeend", botAvatar());
      var bubble = el("div", "v4c-bubble", '<span class="v4c-typing"><i></i><i></i><i></i></span>');
      row.appendChild(bubble); messages.appendChild(row); scrollBottom();
      setTimeout(function () {
        if (my !== session) return resolve();
        row.remove(); addMessage(text, "bot"); resolve();
      }, delay || 550);
    });
  }

  function addSection(label) { var e = el("div", "v4c-section-label"); e.textContent = label; messages.appendChild(e); }

  // items: {label, icon, action, wide?, rich?}
  function addChoices(items, onPick) {
    var box = el("div", "v4c-options");
    items.forEach(function (item) {
      var b = el("button", "v4c-choice" + (item.wide ? " v4c-wide" : "")); b.type = "button";
      var ic = el("span", "v4c-ic", ICON[item.icon] || ICON.help);
      var lbl = el("span", "v4c-lbl");
      if (item.wide) { var strong = el("b"); strong.textContent = item.label; lbl.appendChild(strong); }
      else lbl.textContent = item.label;
      b.appendChild(ic); b.appendChild(lbl);
      if (!item.wide) b.appendChild(el("span", "v4c-chev", ICON.chev));
      b.addEventListener("click", function () {
        clearPending();
        addMessage(item.userText || String(item.label).replace(/\n/g, " "), "user");
        if (item._goBack) { item.action(); return; }
        if (currentScreen) screenHistory.push(currentScreen);
        item.action();
      });
      box.appendChild(b);
    });
    messages.appendChild(box); scrollBottom();
  }

  function clearPending() {
    var nodes = messages.querySelectorAll(".v4c-options,.v4c-section-label");
    for (var i = 0; i < nodes.length; i++) nodes[i].remove();
  }

  // "Talk to FOE" is shown only when it is needed: after an answer, when the bot cannot answer,
  // when the visitor asks for it, or after sharing a resume. Set foeAlwaysVisible:true in
  // V4CAREER_CONFIG to also show it in every menu (as in the original mock-up).
  var MENU_FOE = function () { return CFG.foeAlwaysVisible ? [FOE_ITEM()] : []; };
  var FOE_ITEM = function () { return { label: "Speak with our Team", sub: "(Request a Consultation)", icon: "phone", wide: true, userText: "Speak with the V4Career team", action: showFOEForm }; };

  /* ------------------------------- CONVERSATION ------------------------------ */
  var screenHistory = [];
  var currentScreen = null;
  var faqFoeAllowed = false;
  var skipNextAutoBack = false;
  function markScreen(fn) { currentScreen = fn; }
  function goBack() {
    var previous = screenHistory.pop();
    if (previous) previous();
  }

  // Every menu gets a consistent Back control. History is recorded only when
  // the visitor moves forward, so Back always returns to the previous screen.
  var originalAddChoices = addChoices;
  addChoices = function (items, onPick) {
    var list = items.slice();
    if (skipNextAutoBack) skipNextAutoBack = false;
    else if (screenHistory.length) list.push({ label: "Return to previous options", icon: "home", _goBack: true, action: goBack });
    originalAddChoices(list, onPick);
  };

  function showAudienceCards() {
    markScreen(showAudienceCards);
    addSection("CHOOSE YOUR PROFILE");
    addChoices([
      { label: "  Fresher", icon: "cap", wide: true, action: showFresherEducation },
      { label: "  Experience", icon: "briefcase", wide: true, action: function () {} }
    ]);
  }
  async function showMainMenu() {
    screenHistory = [];
    markScreen(showMainMenu);
    await botSay("Thanks for choosing us. How can I help you?");
    showAudienceCards();
  }
  async function showAudience(type) {
    audience = "fresher";
    faqFoeAllowed = false;
    showFresherEducation();
  }

  async function showFresherEducation() {
    audience = "fresher";
    markScreen(showFresherEducation);
    await botSay("Great! Let's start with your education background.");
    addSection("EDUCATION BACKGROUND");
    addChoices([
      { label: "Arts & Science", icon: "cap", wide: true, action: function () { showPassedOutYear("Arts & Science"); } },
      { label: "Engineering", icon: "cert", wide: true, action: function () { showPassedOutYear("Engineering"); } }
    ]);
  }

  async function showPassedOutYear(education) {
    markScreen(function () { showPassedOutYear(education); });
    await botSay("Which year did you pass out, or expect to graduate?");
    addSection("PASSED-OUT YEAR");
    addChoices(["2022","2023","2024","2025","2026","2027","2028","Other"].map(function (year) {
      return { label: year, icon: "clock", action: function () { showProblemStatements(education, year); } };
    }));
  }

  var FRESHER_PAIN = {
    PS1: { title: "PS1", cause: "Cause", root: "Root for the cause" },
    PS2: { title: "PS2", cause: "Cause", root: "Root for the cause" },
    PS3: { title: "PS3", cause: "Cause", root: "Root for the cause" },
    PS4: { title: "PS4", cause: "Cause", root: "Root for the cause" }
  };

  async function showProblemStatements(education, year) {
    markScreen(function () { showProblemStatements(education, year); });
    await botSay("Thanks! Now let's understand the challenge you are facing. Choose one option below.");
    addSection("SELECT YOUR PROBLEM STATEMENT");
    addChoices(Object.keys(FRESHER_PAIN).map(function (id) {
      return { label: id + " – " + FRESHER_PAIN[id].title, icon: "target", wide: true, action: function () { showCause(id, education, year); } };
    }));
  }

  async function showCause(id, education, year) {
    var item = FRESHER_PAIN[id];
    markScreen(function () { showCause(id, education, year); });
    await botSay("Cause: " + item.cause);
    await botSay("Root for the cause: " + item.root, 350);
    addSection("YOUR NEXT STEP");
    addChoices([{ label: "V4Career Solution", icon: "trend", wide: true, action: function () { showSolutions(id, education, year); } }]);
  }

  async function showSolutions(id, education, year) {
    markScreen(function () { showSolutions(id, education, year); });
    await botSay("Here are two solution options related to your selected problem. Choose one to explore.");
    addSection("V4CAREER SOLUTIONS");
    addChoices([
      { label: "Solution 1", sub: "View details", icon: "doc", wide: true, action: function () { showSolutionContent(id, "Solution 1", education, year); } },
      { label: "Solution 2", sub: "View details", icon: "play", wide: true, action: function () { showSolutionContent(id, "Solution 2", education, year); } }
    ]);
  }

  async function showSolutionContent(id, solution, education, year) {
    markScreen(function () { showSolutionContent(id, solution, education, year); });
    await botSay(solution + " – Add message, video URL or other solution content here.");
    addSection("SOLUTION CONTENT");
    addChoices([
      { label: "Continue", icon: "chev", wide: true, action: function () { showOutcomes(id, education, year); } }
    ]);
  }

  async function showOutcomes(id, education, year) {
    markScreen(function () { showOutcomes(id, education, year); });
    await botSay("By exploring this solution, you can work towards improving your preparation, strengthening relevant skills and presenting your abilities more effectively. Your progress will depend on your learning and consistent practice.");
    addSection("CONTINUE YOUR JOURNEY");
    addChoices([{ label: "Explore student testimonials", icon: "play", wide: true, action: function () { showTestimonials(education, year); } }]);
  }

  async function showTestimonials(education, year) {
    markScreen(function () { showTestimonials(education, year); });
    await botSay("Hear directly from students about their experiences with V4Career.");
    addSection("STUDENT TESTIMONIALS");
    addChoices([
      { label: "Testimonial 1", sub: "Video / message URL", icon: "play", wide: true, action: function () { showAboutV4Career(); } },
      { label: "Testimonial 2", sub: "Video / message URL", icon: "play", wide: true, action: function () { showAboutV4Career(); } },
      { label: "About V4Career", icon: "help", wide: true, action: showAboutV4Career }
    ]);
  }

  async function showAboutV4Career() {
    markScreen(showAboutV4Career);
    await botSay("V4Career supports students and freshers through career programmes, practical learning, resume building, interview preparation and placement assistance. Our focus is to help you strengthen your skills and prepare for career opportunities. Or Video URL");
    addSection("ABOUT V4CAREER");
    addChoices([{ label: "Contact V4Career Team", icon: "phone", wide: true, action: showFOEForm }]);
  }

  async function showV4CareerOverview() {
    markScreen(showV4CareerOverview);
    await botSay("V4Career supports freshers with Career Programs, resume building, interview preparation and placement assistance.");
    addChoices([
      { label: "Understand our career guidance approach", icon: "trend", action: showHowWeDiffer },
      { label: "Explore all available V4Career services", icon: "grid", action: showServices },
      { label: "Review your career preparation challenges", icon: "cap", action: showFresherJourney }
    ]);
  }

  async function showHowWeDiffer() {
    markScreen(showHowWeDiffer);
    await botSay("V4Career focuses on practical industry guidance from experienced professionals, helping freshers connect what they learn with workplace expectations.");
    addChoices([
      { label: "Explore all available V4Career services", icon: "grid", action: showServices },
      { label: "Explore available IT career domains", icon: "cap", action: showCareerPrograms },
      { label: "Return to career guidance options", icon: "help", action: showFresherJourney }
    ]);
  }
  var CAREER_PROGRAMS = [
    ["Artificial Intelligence", "Specialisations in building AI systems, prompt engineering and integrating AI across industries."],
    ["Cloud Computing", "Career programs on AWS, Azure and Google Cloud covering architecture and Infrastructure as a Service (IaaS)."],
    ["Cybersecurity", "Threat Intelligence, Network Defense, Security Operations (SecOps), Governance, Risk and Compliance (GRC)."],
    ["Data Science & Analytics", "Analyze complex datasets using Python, SQL and visualisation tools such as Power BI or Tableau."],
    ["Dev Ops & Automation", "CI/CD pipelines, Infrastructure as Code (IaC), Docker, Kubernetes and Terraform."],
    ["Full stack Infra engineer", "Server hardware, Windows, Virtualization, Storage, Network, Monitoring and Security."],
    ["Full stack development", "Build complete web applications with MERN or Java stacks, often with AI-assisted coding."],
    ["IT Service Management", "ITIL, incident management, problem resolution and continuous improvement."],
    ["Project Management", "Scope, time and budget control, resource management, risk mitigation, stakeholder communication and quality assurance."]
  ];
  async function showServices() {
    markScreen(showServices);
    await botSay("V4Career provides four key services. Select a service to view its details.");
    addChoices([
      { label: "Explore our Career Programs", icon: "cap", action: showCareerPrograms },
      { label: "Explore our Resume Builder", icon: "doc", action: function () { showServiceDetails("resume"); } },
      { label: "Explore our mock interview sessions", icon: "target", action: function () { showServiceDetails("interview"); } },
      { label: "Explore our placement assistance services", icon: "people", action: function () { showServiceDetails("placement"); } }
    ]);
  }
  async function showCareerPrograms() {
    markScreen(showCareerPrograms);
    await botSay("Please select the IT domain you would like to explore. I can provide its published overview to help you assess its relevance to your career objectives.");
    addChoices(CAREER_PROGRAMS.map(function (p) { return { label: p[0], icon: "grid", action: function () { showCareerProgramDetail(p); } }; }));
  }
  async function showCareerProgramDetail(program) {
    markScreen(function () { showCareerProgramDetail(program); });
    await botSay(program[0] + ": " + program[1] + " V4Career programmes include live mentor-led sessions and real-world projects; the detailed syllabus is being confirmed.");
    addChoices([
      { label: "Explore other career programmes", icon: "grid", action: showCareerPrograms },
      { label: "Review programme delivery formats", icon: "help", action: function () { botSay("V4Career programmes are delivered through live mentor-led sessions and include real-world projects."); } },
      { label: "Request detailed programme information", icon: "phone", action: showFOEForm }
    ]);
  }
  async function showCareerMonths(program) {
    markScreen(function () { showCareerMonths(program); });
    await botSay("The website describes beginner, intermediate and advanced learning levels, but it does not publish a confirmed duration or fee for " + program[0] + ". Please ask about the level or request current programme details.");
    addChoices([{ label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(true); } }]);
  }
  async function showCareerPrice(program, duration, level, amount, details) {
    markScreen(function () { showCareerPrice(program, duration, level, amount, details); });
    await botSay("A verified fee or duration is not currently available for this programme. The V4Career team can confirm the applicable options based on your background and objectives.");
    addChoices([{ label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(true); } }]);
  }
  async function showServiceDetails(service) {
    var data = {
      resume: { title: "Resume Builder", outcome: "An ATS-optimised, recruiter-focused resume with relevant keywords, measurable results and tailoring to your industry and target role." },
      interview: { title: "Interview Mock-Up Sessions", outcome: "Realistic practice with experienced IT professionals. Sessions can cover technical and HR rounds, answer structure, communication, body language and actionable feedback." },
      placement: { title: "Placement Assistance", outcome: "Support connecting with relevant opportunities through IT employer and industry contacts. Outcomes and timelines depend on your profile, target role and market conditions; placement is not guaranteed." }
    }[service];
    markScreen(function () { showServiceDetails(service); });
    await botSay(data.title + ". " + data.outcome + " Current fees and service-specific terms are not published here.");
    addChoices([{ label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(true); } }]);
  }
  async function showServicePricing(service, data) {
    markScreen(function () { showServicePricing(service, data); });
    await botSay("Current approved fees are not listed on the public website.");
    addChoices([{ label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(true); } }]);
  }
  async function showServiceAmount(service, data, price) {
    markScreen(function () { showServiceAmount(service, data, price); });
    await botSay("I can't verify a current price for this service from the public website.");
    addChoices([{ label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(true); } }]);
  }

  async function showFAQ(allowFOE) {
    faqFoeAllowed = true;
    markScreen(function () { showFAQ(true); });
    await botSay("The following frequently asked questions address common programme and service-related queries. Please select a topic to view the relevant information.");

    var faqChoices = [
      { label: "Are sessions online or in person?", icon: "laptop", action: function () { answerFAQ("mode"); } },
      { label: "What are the session timings?", icon: "clock", action: function () { answerFAQ("timings"); } },
      { label: "Are weekday and weekend batches available?", icon: "grid", action: function () { answerFAQ("batches"); } },
      { label: "Are session recordings available?", icon: "play", action: function () { answerFAQ("recordings"); } },
      { label: "What is the programme duration?", icon: "clock", action: function () { answerFAQ("duration"); } },
      { label: "Programme fees and payment options", icon: "rupee", action: function () { answerFAQ("fees"); } },
      { label: "Review the registration process", icon: "check", action: function () { answerFAQ("payment"); } },
      FOE_ITEM()
    ];
    addChoices(faqChoices);
  }

  async function answerFAQ(key) {
    markScreen(function () { answerFAQ(key); });
    if (key === "about") {
      await botSay("V4Career helps professionals become the go-to person in their field through practitioner-led learning, experienced IT professionals, industry-specific mentoring, practical learning and career-focused outcomes.", 650);
    } else if (key === "difference") {
      await botSay("V4Career follows a practitioner-led approach rather than a traditional classroom-driven model. It highlights experienced IT professionals, industry-specific mentoring, practical learning and career-focused outcomes.", 650);
    } else {
      var entry = FAQ[key];
      if (!entry) { await botSay("I can provide information on the available V4Career topics. Please select one of the options below."); return showFAQ(faqFoeAllowed); }
      await botSay(entry.a, 650);
    }
    var choices = [
      { label: "Explore additional frequently asked questions", icon: "help", action: function () { showFAQ(faqFoeAllowed); } }
    ];
    if (faqFoeAllowed) choices.push(FOE_ITEM());
    addChoices(choices);
  }

  async function showFOEForm() {
    await botSay("To request a consultation with the V4Career team, please provide the details below.", 600);
    var row = el("div", "v4c-message bot");
    row.insertAdjacentHTML("beforeend", botAvatar());
    var bubble = el("div", "v4c-bubble v4c-form-bubble");
    bubble.innerHTML =
      '<form class="v4c-foe-form" novalidate>' +
        '<label>Your name<input name="name" required maxlength="80" placeholder="Enter your full name" autocomplete="name"></label>' +
        '<label>Mobile number<input name="phone" type="tel" inputmode="tel" autocomplete="tel" required placeholder="Enter your mobile number"></label>' +
        '<label>Interested service<select name="service"><option>Career Development Programs</option><option>Resume Building</option><option>Interview Mock-Up Sessions</option><option>Placement Assistance</option><option>Not decided</option></select></label>' +
        '<button class="v4c-submit" type="submit">Submit Consultation Request</button>' +
      '</form>';
    row.appendChild(bubble); messages.appendChild(row);
    bubble.querySelector("form").addEventListener("submit", submitFOE);
    scrollBottom();
    skipNextAutoBack = true;
    addChoices([]); // Intentionally no Back button in the FOE flow
    var first = bubble.querySelector("input"); if (first) first.focus({ preventScroll: true });
  }

  function normalisePhone(raw) {
    var s = String(raw || "").trim();
    var digits = s.replace(/\D/g, "");
    if (digits.length < 8 || digits.length > 15) return null;
    if (s.charAt(0) === "+") return "+" + digits;
    if (digits.length === 10 && CFG.defaultCountryCode) return "+" + CFG.defaultCountryCode + digits;
    return "+" + digits;
  }

  async function submitFOE(event) {
    event.preventDefault();
    var f = event.currentTarget;
    var name = f.elements.name.value.trim();
    if (!name) { f.elements.name.setCustomValidity("Please enter your name."); f.elements.name.reportValidity(); f.elements.name.addEventListener("input", function () { this.setCustomValidity(""); }, { once: true }); return; }
    var phone = normalisePhone(f.elements.phone.value);
    if (!phone) { var p = f.elements.phone; p.setCustomValidity("Please enter a valid mobile number (8 to 15 digits)."); p.reportValidity(); p.addEventListener("input", function () { p.setCustomValidity(""); }, { once: true }); return; }

    var payload = {
      event: "v4career_foe_call_request",
      name: name, phone: phone, service: f.elements.service.value,
      audience: audience || "not specified", source: "v4career_chatbot",
      pageUrl: location.href, createdAt: new Date().toISOString()
    };
    var btn = f.querySelector(".v4c-submit"); btn.disabled = true; btn.textContent = "Submitting consultation request...";
    try {
      if (CFG.webhookUrl) {
        var ctrl = ("AbortController" in window) ? new AbortController() : null;
        var timer = ctrl ? setTimeout(function () { ctrl.abort(); }, 15000) : null;
        var res = await fetch(CFG.webhookUrl, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(payload), signal: ctrl ? ctrl.signal : undefined });
        if (timer) clearTimeout(timer);
        if (!res.ok) throw new Error("Webhook returned " + res.status);
      } else {
        console.info("V4Career FOE demo request (no n8n webhook configured):", payload);
      }
      f.querySelectorAll("input,select,button").forEach(function (n) { n.disabled = true; });
      btn.textContent = "Request submitted \u2713";
      await botSay("Thank you, " + name + ". Your consultation request has been submitted. A member of the V4Career team will contact you.", 600);
      // FOE handoff is a terminal flow; no Back button is shown.
    } catch (err) {
      console.error("V4Career FOE request failed:", err);
      addMessage("We could not submit your request at this time. Please retry or contact the V4Career support team.", "bot");
      btn.disabled = false; btn.textContent = "Retry Submission";
    }
  }


  function updateJourneyFromText(value) {
    var q = String(value || "").toLowerCase();
    var map = [
      ["ats", /ats|resume.*reject|cv.*reject|resume.*screen/],
      ["callbacks", /interview call|no call|not getting.*call|no response|no reply|application.*ignored/],
      ["knowledge", /practical|project|subject knowledge|don't know.*build|cannot.*apply/],
      ["interview", /interview|nervous|fear|answer.*question/],
      ["direction", /which.*career|career.*choose|confused.*domain|not sure.*field/]
    ];
    map.some(function (entry) {
      if (entry[1].test(q)) { journeyState.painPoint = entry[0]; journeyState.stage = "understand"; return true; }
      return false;
    });
    var role = q.match(/\b(java|python|full.?stack|frontend|backend|data analyst|data science|cloud|cybersecurity|devops|ai)\b/);
    if (role) journeyState.targetRole = role[0];
    var edu = q.match(/\b(b\.?e\.?|b\.?tech|bca|bsc|mca|m\.?tech|final year|graduate|fresher)\b/);
    if (edu) journeyState.education = edu[0];
    if (/college project/.test(q)) journeyState.projects = "college project";
    else if (/no project|haven't.*project|without project/.test(q)) journeyState.projects = "no project yet";
  }

  function addJourneyChoices() {
    var key = journeyState.painPoint;
    var choices = [];
    if (key) {
      choices.push({ label: "Understand the reasons behind this", icon: "help", action: function () { showFresherPain(key, "reason"); } });
      choices.push({ label: "Explore our available career services", icon: "trend", action: function () { showFresherPain(key, "solution"); } });
    } else {
      choices.push({ label: "Review your career preparation challenges", icon: "cap", action: showFresherJourney });
    }
    choices.push({ label: "Explore our Career Programs", icon: "cap", action: showCareerPrograms });
    choices.push({ label: "Request a career consultation", icon: "phone", action: showFOEForm });
    addChoices(choices);
  }

  function handleTyped(value) {
    var q = value.toLowerCase().trim();
    updateJourneyFromText(value);
    if (/^(hi|hii|hello|hey|menu|start|help|home)\b/.test(q)) { showMainMenu(); return; }
    if (/talk to foe|speak to|call me|request.*call|\bfoe\b|contact|representative/.test(q)) { showFOEForm(); return; }
    if (/^(services|show services|what services do you offer)\??$/.test(q)) { showServices(); return; }
    if (/^(fresh(er)?|graduate)$/.test(q)) { showAudience("fresher"); return; }
    if (/^(experienced|working professional)$/.test(q)) { showFresherJourney(); return; }
    if (/^thank(s| you)?[!. ]*$/.test(q)) {
      (async function () { await botSay("You are welcome. Would you like assistance with another V4Career service or career-related query?"); addChoices([{ label: "Return to main menu", icon: "home", action: showMainMenu }]); })();
      return;
    }
    botSay("Please choose one of the cards above so I can guide you through the right steps.");
  }

  /* ----------------------------- OPEN / CLOSE / FIT ----------------------------- */
  function openPanel() {
    panel.classList.add("v4c-open"); panel.setAttribute("aria-hidden", "false");
    launcher.setAttribute("aria-expanded", "true"); root.classList.add("v4c-is-open");
    fit(); setTimeout(function () { if (window.innerWidth > 560) input.focus({ preventScroll: true }); scrollBottom(); }, 230);
  }
  function minimizePanel() {
    panel.classList.remove("v4c-open"); panel.setAttribute("aria-hidden", "true");
    launcher.setAttribute("aria-expanded", "false"); root.classList.remove("v4c-is-open");
    emojiPop.classList.remove("v4c-show");
  }
  function resetChat() {
    session++; audience = "fresher"; aiHistory = []; journeyState = { audience: "fresher", painPoint: null, stage: "discover", education: null, targetRole: null, skills: [], projects: null, preferences: [] }; screenHistory = []; currentScreen = null; faqFoeAllowed = false; skipNextAutoBack = false; messages.innerHTML = ""; input.value = "";
    addWelcome();
  }
  function closePanel() { minimizePanel(); setTimeout(resetChat, 260); }   // close = end chat

  // Keep the exact proportions of the design on short / narrow screens by scaling the whole panel.
  function fit() {
    var W = 520, H = 704, rightOffset = 108, bottomOffset = 48, margin = 12;
    var s = 1;
    if (window.innerWidth > 560) {
      s = Math.min(1, (window.innerHeight - bottomOffset - margin) / H, (window.innerWidth - rightOffset - margin) / W);
      s = Math.max(0.55, s);
    }
    root.style.setProperty("--v4c-fit", String(s));
  }

  /* --------------------------------- EVENTS --------------------------------- */
  launcher.addEventListener("click", function () { panel.classList.contains("v4c-open") ? minimizePanel() : openPanel(); });
  root.querySelector("#v4c-close").addEventListener("click", closePanel);
  root.querySelector("#v4c-minimize").addEventListener("click", minimizePanel);
  document.addEventListener("keydown", function (e) { if (e.key === "Escape" && panel.classList.contains("v4c-open")) minimizePanel(); });
  window.addEventListener("resize", fit);

  function submitTyped() {
    var value = input.value.trim(); if (!value) return;
    input.value = ""; emojiPop.classList.remove("v4c-show");
    clearPending(); addMessage(value, "user"); handleTyped(value);
  }
  form.addEventListener("submit", function (e) { e.preventDefault(); submitTyped(); });
  root.querySelector("#v4c-send").addEventListener("click", submitTyped);

  // Emoji picker
  EMOJIS.forEach(function (em) {
    var b = el("button"); b.type = "button"; b.textContent = em; b.setAttribute("aria-label", "Insert " + em);
    b.addEventListener("click", function () {
      var s = input.selectionStart == null ? input.value.length : input.selectionStart;
      var e2 = input.selectionEnd == null ? s : input.selectionEnd;
      input.value = input.value.slice(0, s) + em + input.value.slice(e2);
      input.focus(); var pos = s + em.length; try { input.setSelectionRange(pos, pos); } catch (x) {}
      emojiPop.classList.remove("v4c-show");
    });
    emojiPop.appendChild(b);
  });
  root.querySelector("#v4c-emoji-btn").addEventListener("click", function (e) { e.stopPropagation(); emojiPop.classList.toggle("v4c-show"); });
  root.addEventListener("click", function (e) { if (!emojiPop.contains(e.target)) emojiPop.classList.remove("v4c-show"); });

  // Attach resume (file is NOT uploaded anywhere; FOE collects it securely)
  root.querySelector("#v4c-attach").addEventListener("click", function () { fileInput.click(); });
  fileInput.addEventListener("change", async function () {
    var f = fileInput.files && fileInput.files[0]; if (!f) return;
    var name = f.name.length > 34 ? f.name.slice(0, 31) + "..." : f.name;
    fileInput.value = "";
    clearPending(); addMessage("\uD83D\uDCCE " + name, "user");
    await botSay("Thank you for sharing your resume. For secure handling, please use the consultation request option so the V4Career team can receive and review it.", 650);
    addChoices([{ label: "Return to frequently asked questions", icon: "help", action: function () { showFAQ(faqFoeAllowed); } }]);
  });

  /* ---------------------------------- START --------------------------------- */
  resetChat(); fit();
  if (CFG.autoOpen) openPanel();

  window.V4CareerChatbot = { open: openPanel, close: closePanel, minimize: minimizePanel, reset: resetChat, showFAQ: showFAQ, showMainMenu: showMainMenu };
})();
