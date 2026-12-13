// Walkie phone page: push to talk (Web Speech API), answers read aloud, Today figures, traces.
// Plain JavaScript, no build step, no third-party code. ASCII only.
(function () {
  "use strict";
  var API = "/walkie/api";
  var $ = function (s, el) { return (el || document).querySelector(s); };
  var busy = false;

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }

  function api(path, body) {
    var opt = body === undefined ? {} : { method: "POST", headers: { "Content-Type": "application/json", "X-Walkie": "1" }, body: JSON.stringify(body) };
    return fetch(API + path, opt).then(function (r) {
      return r.json().then(function (j) { if (!r.ok) throw new Error(j.error || r.statusText); return j; });
    });
  }

  // ---------------------------------------------------------------- tabs
  document.querySelectorAll(".tabs button").forEach(function (b) {
    b.addEventListener("click", function () { show(b.dataset.tab); });
  });
  function show(tab) {
    document.querySelectorAll(".tabs button").forEach(function (x) { x.classList.toggle("on", x.dataset.tab === tab); });
    document.querySelectorAll(".pane").forEach(function (p) { p.classList.toggle("on", p.id === tab); });
    if (tab === "today") loadDashboard();
    if (tab === "traces") loadTraces();
  }

  // ---------------------------------------------------------------- status
  function loadStatus() {
    api("/status").then(function (s) {
      var m = s.llm || {};
      var model = m.reachable ? (m.modelReady ? m.model : m.model + " (downloading)") : "no model, answers from tools";
      $("#status").innerHTML = '<span class="dot ' + (m.reachable && m.modelReady ? "ok" : "warn") + '"></span>' + esc(model) +
        ' <span class="sep">|</span> ' + esc(s.embedder) + ' <span class="sep">|</span> data as of ' + esc(s.asOf);
    }).catch(function () { $("#status").textContent = "API unreachable"; });
  }

  // ---------------------------------------------------------------- talk
  function ask(question, channel) {
    question = (question || "").trim();
    if (!question || busy) return;
    busy = true;
    var node = $("#tpl-turn").content.firstElementChild.cloneNode(true);
    $(".you", node).textContent = question;
    $(".say", node).innerHTML = '<span class="thinking">Walkie is checking SCO<i>.</i><i>.</i><i>.</i></span>';
    $("#log").appendChild(node);
    node.scrollIntoView({ behavior: "smooth", block: "end" });
    api("/ask", { question: question, channel: channel || "text" }).then(function (a) {
      render(node, a);
      if ($("#speak").checked) speak(a.answer);
    }).catch(function (e) {
      $(".say", node).textContent = "Sorry, that failed: " + e.message;
    }).then(function () { busy = false; });
  }

  function render(node, a) {
    $(".say", node).textContent = a.answer;
    var meta = [];
    meta.push('<span class="chip tool">' + esc(a.tool) + "</span>");
    meta.push('<span class="chip ' + (a.grounded ? "good" : "bad") + '">' + (a.answerSource === "model" ? "model answer, checked" : "tool answer") + "</span>");
    meta.push('<span class="chip">plan: ' + esc(a.planSource) + "</span>");
    meta.push('<span class="chip">' + (a.totalMs / 1000).toFixed(1) + " s</span>");
    meta.push('<a class="chip link" href="#" data-session="' + a.session + '">trace</a>');
    $(".meta", node).innerHTML = meta.join(" ");
    $(".meta a", node).addEventListener("click", function (e) { e.preventDefault(); show("traces"); openTrace(a.session); });
    $(".cards", node).innerHTML = (a.cards || []).map(card).join("") +
      (a.sources && a.sources.length ? '<p class="sources">From: ' + a.sources.map(esc).join("; ") + "</p>" : "");
    var acts = $(".actions", node);
    acts.innerHTML = '<button class="thumb" data-s="1" aria-label="Good answer">&#9650;</button><button class="thumb" data-s="-1" aria-label="Bad answer">&#9660;</button>';
    acts.querySelectorAll(".thumb").forEach(function (b) {
      b.addEventListener("click", function () {
        api("/feedback", { turnId: a.id, score: +b.dataset.s }).then(function () {
          acts.querySelectorAll(".thumb").forEach(function (x) { x.classList.toggle("on", x === b); });
        });
      });
    });
    var confirm = $(".confirm button", node);
    if (confirm) {
      confirm.addEventListener("click", function () {
        confirm.disabled = true;
        api("/issue", { note: a.args.note || a.question, turnId: a.id, subject: a.args.item || a.args.supplier || "" }).then(function (r) {
          confirm.outerHTML = '<span class="chip good">created ' + esc(r.uid) + "</span>";
          if ($("#speak").checked) speak("Logged. The shift lead will see it at the next review.");
        }).catch(function (e) { confirm.disabled = false; confirm.textContent = "Failed (" + e.message + "), tap to retry"; });
      });
    }
  }

  function card(c) {
    if (c.type === "table") {
      return '<div class="card"><h4>' + esc(c.title) + '</h4><table><thead><tr>' + c.columns.map(function (h) { return "<th>" + esc(h) + "</th>"; }).join("") +
        "</tr></thead><tbody>" + c.rows.map(function (r) { return "<tr>" + r.map(function (v) { return "<td>" + esc(v) + "</td>"; }).join("") + "</tr>"; }).join("") + "</tbody></table></div>";
    }
    if (c.type === "figures") {
      return '<div class="card"><h4>' + esc(c.title) + '</h4><div class="figs">' + c.items.map(function (f) {
        return '<div class="fig"><b>' + esc(f[1] == null ? "-" : f[1]) + "</b><span>" + esc(f[0]) + "</span></div>";
      }).join("") + "</div></div>";
    }
    if (c.type === "lot") {
      var l = c.lot;
      var head = l ? '<div class="lot"><b>' + esc(l.lotNumber) + "</b><span>" + esc(l.available) + " available, expires " + esc(l.expires) + " (" + esc(l.daysLeft) + " days), " + esc(l.zone) + "</span></div>"
        : '<div class="lot none">No lot with enough shelf life left</div>';
      var sk = (c.skipped || []).map(function (s) { return "<li>" + esc(s.lotNumber) + ": " + esc(s.reason) + (s.expires ? " (" + esc(s.expires) + ")" : "") + "</li>"; }).join("");
      return '<div class="card"><h4>' + esc(c.title) + "</h4>" + head + (sk ? '<p class="muted">Skipped</p><ul class="skipped">' + sk + "</ul>" : "") + "</div>";
    }
    if (c.type === "passages") {
      return '<div class="card"><h4>' + esc(c.title) + "</h4>" + c.items.map(function (p) { return '<p><b>' + esc(p[0]) + ".</b> " + esc(p[1]) + "</p>"; }).join("") + "</div>";
    }
    if (c.type === "confirm") {
      return '<div class="card confirm"><h4>' + esc(c.title) + '</h4><p>"' + esc(c.note) + '"</p><button>Confirm: create the issue in SCO</button></div>';
    }
    return "";
  }

  $("#ask").addEventListener("submit", function (e) { e.preventDefault(); var q = $("#q").value; $("#q").value = ""; ask(q, "text"); });
  document.querySelectorAll("#chips button").forEach(function (b) { b.addEventListener("click", function () { ask(b.textContent, "text"); }); });

  // ---------------------------------------------------------------- voice
  function speak(text) {
    if (!window.speechSynthesis || !text) return;
    window.speechSynthesis.cancel();
    var u = new SpeechSynthesisUtterance(text);
    var voices = window.speechSynthesis.getVoices().filter(function (v) { return /^en/i.test(v.lang); });
    var pick = voices.filter(function (v) { return /Samantha|Google US English|Jenny|Aria|Natural/i.test(v.name); })[0] || voices[0];
    if (pick) u.voice = pick;
    u.rate = 1.03;
    window.speechSynthesis.speak(u);
  }

  var Rec = window.SpeechRecognition || window.webkitSpeechRecognition;
  var ptt = $("#ptt");
  if (!Rec) {
    ptt.classList.add("off");
    $(".label", ptt).textContent = "Voice needs Chrome, Edge or Safari";
  } else {
    var rec = null, heard = "", live = false;
    var start = function (e) {
      e.preventDefault();
      if (live || busy) return;
      if (window.speechSynthesis) window.speechSynthesis.cancel();
      rec = new Rec();
      rec.lang = "en-US";
      rec.interimResults = true;
      rec.continuous = true;
      heard = "";
      rec.onresult = function (ev) {
        var t = "";
        for (var i = 0; i < ev.results.length; i++) t += ev.results[i][0].transcript;
        heard = t;
        $("#q").value = t;
      };
      var micError = "";
      rec.onerror = function (ev) { micError = ev.error; };
      rec.onend = function () {
        live = false;
        ptt.classList.remove("live");
        $(".label", ptt).textContent = micError ? "Mic: " + micError + " (hold to retry)" : "Hold to talk";
        if (heard.trim()) { $("#q").value = ""; ask(heard, "voice"); }
      };
      rec.start();
      live = true;
      ptt.classList.add("live");
      $(".label", ptt).textContent = "Listening...";
    };
    var stop = function (e) { e.preventDefault(); if (rec && live) rec.stop(); };
    ptt.addEventListener("pointerdown", start);
    ptt.addEventListener("pointerup", stop);
    ptt.addEventListener("pointerleave", stop);
    document.addEventListener("keydown", function (e) { if (e.code === "Space" && document.activeElement === document.body && !e.repeat) start(e); });
    document.addEventListener("keyup", function (e) { if (e.code === "Space" && document.activeElement === document.body) stop(e); });
  }

  // ---------------------------------------------------------------- today
  function loadDashboard() {
    api("/dashboard").then(function (d) {
      var issues = (d.issues || []).map(function (i) {
        return '<li><span class="sev s' + i.severity + '">' + esc(i.category) + "</span> " + esc(i.description) + ' <span class="muted">' + esc(i.uid) + "</span></li>";
      }).join("");
      $("#dash").innerHTML = '<p class="say big">' + esc(d.say) + '</p><button id="readout" class="ghost">Read it to me</button>' +
        (d.cards || []).map(card).join("") +
        '<div class="card"><h4>Open Walkie issues in SCO</h4>' + (issues ? '<ul class="issues">' + issues + "</ul>" : '<p class="muted">None.</p>') + "</div>";
      $("#readout").addEventListener("click", function () { speak(d.say); });
    }).catch(function (e) { $("#dash").innerHTML = '<p class="bad">' + esc(e.message) + "</p>"; });
  }

  // ---------------------------------------------------------------- traces
  function loadTraces() {
    api("/traces?limit=40").then(function (t) {
      var s = t.stats || {};
      $("#stats").innerHTML = s.turns ? [
        ["Questions", s.turns], ["Grounded", s.groundedPct + "%"], ["Model answers", s.modelAnswerPct + "%"], ["Model plans", s.modelPlanPct + "%"],
        ["Avg time", s.avgSeconds + " s"], ["Tokens", (s.promptTokens + s.completionTokens).toLocaleString()], ["Thumbs", s.thumbsUp + " up / " + s.thumbsDown + " down"]
      ].map(function (f) { return '<div class="fig"><b>' + esc(f[1]) + "</b><span>" + esc(f[0]) + "</span></div>"; }).join("") : '<p class="muted">No questions yet.</p>';
      $("#turns").innerHTML = t.turns.map(function (r) {
        return '<button class="turnrow" data-session="' + r.session + '"><span class="q">' + esc(r.question) + '</span><span class="muted">' + esc(r.tool) + " | " +
          (r.totalMs / 1000).toFixed(1) + " s | " + r.tokens + " tok" + (r.grounded ? "" : " | <b class=bad>replaced</b>") + "</span></button>";
      }).join("");
      $("#turns").querySelectorAll(".turnrow").forEach(function (b) { b.addEventListener("click", function () { openTrace(b.dataset.session); }); });
    }).catch(function (e) { $("#stats").innerHTML = '<p class="bad">' + esc(e.message) + "</p>"; });
  }

  function openTrace(session) {
    api("/trace/" + session).then(function (t) {
      var total = 1;
      t.spans.forEach(function (s) { total = Math.max(total, s.startMs + (s.ms || 0)); });
      var turn = t.turn || {};
      var head = '<h3>' + esc(turn.question) + '</h3><p class="say">' + esc(turn.answer) + '</p><p class="muted">Session ' + t.session +
        " | " + esc(turn.embedder) + " | " + esc(turn.model || "no model call") + " | " + turn.promptTokens + "+" + turn.completionTokens + " tokens | " +
        (turn.planNotes ? esc(turn.planNotes) : "") + '</p><p><a href="' + esc(t.visualTrace) + '" target="_blank" rel="noopener">Open in the IRIS Visual Trace</a> (Management Portal login)</p>';
      var rows = t.spans.map(function (s, i) {
        var left = (100 * s.startMs / total).toFixed(1), width = Math.max(0.8, 100 * (s.ms || 0) / total).toFixed(1);
        var name = s.target + (s.purpose ? " (" + s.purpose + ")" : "");
        return '<details class="span"><summary><span class="sn">' + esc(name) + '</span><span class="bar"><i style="left:' + left + "%;width:" + width + '%"></i></span><span class="ms">' +
          (s.ms == null ? "-" : s.ms + " ms") + "</span></summary><div class=\"io\"><div><h5>Request</h5><pre>" + esc(JSON.stringify(s.request, null, 2)) +
          "</pre></div><div><h5>Response</h5><pre>" + esc(JSON.stringify(s.response, null, 2)) + "</pre></div></div></details>";
      }).join("");
      $("#trace").innerHTML = head + '<div class="spans">' + rows + "</div>";
    }).catch(function (e) { $("#trace").innerHTML = '<p class="bad">' + esc(e.message) + "</p>"; });
  }

  loadStatus();
  setInterval(loadStatus, 30000);
})();
