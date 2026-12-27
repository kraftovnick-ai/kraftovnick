(function () {
  'use strict';
  // Сайт «Фаворит» внутри блока «HTML-код» Craftum.
  // Всё внутри этой функции: глобальных переменных нет, элементы ищем только внутри #favorit-app.
  // Ссылки на мессенджеры и модуль чата подставляет build-craftum.ps1 из «САЙТ ФАВОРИТ.html»
  // (там объект FAV_LINKS — ВСТАВИТЬ ССЫЛКИ меняются только в оригинале, потом пересобрать).
  /*@FAV_LINKS@*/
  /*@FAV_STORY@*/
  /*@FAV_REVIEWS@*/

  var root = document.getElementById('favorit-app');
  if (!root || root.getAttribute('data-fav-ready')) return;
  root.setAttribute('data-fav-ready', '1');
  root.classList.add('fav-js'); // без этого класса (скрипт не запустился) всё содержимое видно сразу, без анимаций

  var $ = function (sel) { return root.querySelector(sel); };
  var $$ = function (sel) { return Array.prototype.slice.call(root.querySelectorAll(sel)); };
  var mq = function (q) { return window.matchMedia ? window.matchMedia(q) : { matches: false }; };
  var reduceMotion = mq('(prefers-reduced-motion: reduce)').matches;
  var isFinePointer = mq('(hover: hover) and (pointer: fine)').matches;

  // ---------- На всю ширину окна без горизонтальной прокрутки (учёт полосы прокрутки) ----------
  var setScrollbarWidth = function () {
    var sbw = window.innerWidth - document.documentElement.clientWidth;
    root.style.setProperty('--fav-sbw', (sbw > 0 ? sbw : 0) + 'px');
  };
  setScrollbarWidth();
  window.addEventListener('resize', setScrollbarWidth);

  // ---------- Тема: атрибут data-theme ставится на #favorit-app ----------
  var THEME_KEY = 'favorit-theme';
  try { var saved = localStorage.getItem(THEME_KEY); if (saved) root.setAttribute('data-theme', saved); } catch (e) {}
  var systemDark = mq('(prefers-color-scheme: dark)');
  var themeBtn = $('#fav-theme-toggle');
  if (themeBtn) {
    themeBtn.addEventListener('click', function () {
      var t = root.getAttribute('data-theme');
      var isDark = t ? t === 'dark' : systemDark.matches;
      var next = isDark ? 'light' : 'dark';
      root.setAttribute('data-theme', next);
      try { localStorage.setItem(THEME_KEY, next); } catch (e) {}
    });
  }

  // ---------- Шапка: тень, когда блок прокручен ----------
  var header = $('#fav-site-header');
  var onScroll = function () {
    if (header) header.classList.toggle('is-scrolled', root.getBoundingClientRect().top < -8);
  };
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  // ---------- Мобильное меню ----------
  var menuToggle = $('#fav-menu-toggle');
  var nav = $('#fav-primary-nav');
  var setMenu = function (open) {
    if (!nav || !menuToggle) return;
    nav.classList.toggle('is-open', open);
    menuToggle.setAttribute('aria-expanded', open ? 'true' : 'false');
    menuToggle.setAttribute('aria-label', open ? 'Закрыть меню' : 'Открыть меню');
  };
  if (menuToggle && nav) {
    menuToggle.addEventListener('click', function () { setMenu(!nav.classList.contains('is-open')); });
  }
  document.addEventListener('keydown', function (e) { if (e.key === 'Escape') setMenu(false); });

  // ---------- Якорные ссылки (#fav-...) — плавная прокрутка внутри страницы Craftum ----------
  $$('a[href^="#fav-"]:not([data-doc])').forEach(function (link) {
    link.addEventListener('click', function (e) {
      var target = root.querySelector(link.getAttribute('href'));
      if (!target) return;
      e.preventDefault();
      setMenu(false);
      target.scrollIntoView({ behavior: reduceMotion ? 'auto' : 'smooth', block: 'start' });
    });
  });

  // ---------- Заголовки секций: слова появляются по очереди (анимации эмодзи сохраняются) ----------
  $$('.section-head h2, .col-head h2').forEach(function (h) {
    var nodes = Array.prototype.slice.call(h.childNodes);
    var i = 0;
    h.innerHTML = '';
    h.classList.add('word-stagger');
    var addWord = function (content) {
      var s = document.createElement('span');
      s.className = 'word';
      if (typeof content === 'string') s.textContent = content; else s.appendChild(content);
      s.style.transitionDelay = (i++ * 45) + 'ms';
      h.appendChild(s);
    };
    nodes.forEach(function (n) {
      if (n.nodeType === 3) {
        n.textContent.split(/(\s+)/).forEach(function (part) {
          if (!part) return;
          if (/^\s+$/.test(part)) h.appendChild(document.createTextNode(' '));
          else addWord(part);
        });
      } else {
        addWord(n);
      }
    });
  });

  // ---------- Сообщения в чатах появляются по очереди ----------
  $$('.chat-body').forEach(function (body) {
    Array.prototype.slice.call(body.querySelectorAll('.reveal')).forEach(function (m, idx) {
      m.style.transitionDelay = (idx * 140) + 'ms';
    });
  });

  // ---------- Появление блоков при прокрутке ----------
  var reveals = $$('.reveal');
  if ('IntersectionObserver' in window) {
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add('in-view');
          Array.prototype.slice.call(entry.target.querySelectorAll('.word-stagger')).forEach(function (w) { w.classList.add('in-view'); });
          io.unobserve(entry.target);
        }
      });
    }, { threshold: 0.12, rootMargin: '0px 0px -30px 0px' });
    reveals.forEach(function (el) { io.observe(el); });
  } else {
    reveals.concat($$('.word-stagger')).forEach(function (el) { el.classList.add('in-view'); });
  }

  // ---------- Лёгкий 3D-наклон клипов и карточек к курсору (только мышь) ----------
  if (isFinePointer && !reduceMotion) {
    $$('.clip, .dir-card, .sci-card').forEach(function (card) {
      card.addEventListener('mousemove', function (e) {
        var r = card.getBoundingClientRect();
        var px = (e.clientX - r.left) / r.width - 0.5;
        var py = (e.clientY - r.top) / r.height - 0.5;
        card.style.transition = 'box-shadow .35s ease';
        card.style.transform = 'perspective(800px) rotateX(' + (-py * 7).toFixed(2) + 'deg) rotateY(' + (px * 7).toFixed(2) + 'deg) translateY(-4px)';
      });
      card.addEventListener('mouseleave', function () {
        card.style.transition = 'transform .5s cubic-bezier(.22,1,.36,1), box-shadow .35s ease';
        card.style.transform = '';
      });
    });
  } else {
    // ---------- Телефоны: лёгкий отклик кнопки на нажатие ----------
    $$('.btn').forEach(function (btn) {
      btn.addEventListener('pointerdown', function () {
        btn.classList.add('is-tapped');
        setTimeout(function () { btn.classList.remove('is-tapped'); }, 320);
      });
    });
  }

  /*@CHAT_MODULE@*/
  favChatInit(root, FAV_LINKS);

  /*@STORY_MODULE@*/
  favStoryInit(root, FAV_STORY);

  /*@REVIEWS_MODULE@*/
  favReviewsInit(root, FAV_REVIEWS);
})();
