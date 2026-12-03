/* Framed. — shared app code
 * - connects to Supabase
 * - protects pages (redirects to login.html when signed out)
 * - builds the sidebar / header / mobile nav / modal around each page
 * - loads the user's profile + progress stats
 */
(function () {
  const cfg = window.FRAMED_CONFIG;
  const sb = window.supabase.createClient(cfg.SUPABASE_URL, cfg.SUPABASE_KEY);
  window.sb = sb;

  const esc = (s) =>
    String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

  const framed = { sb, esc, user: null, profile: null, stats: null };
  window.framed = framed;

  const page = document.body.dataset.page || 'dashboard';

  // ---------- Modal helpers (global, used by inline page scripts) ----------
  window.openStudioModal = function (title, bodyHtml, actionHtml) {
    document.getElementById('modal-title').textContent = title;
    document.getElementById('modal-body').innerHTML = bodyHtml;
    document.getElementById('modal-actions').innerHTML =
      actionHtml ||
      '<button type="button" onclick="closeStudioModal()" class="px-4 py-2 rounded-lg bg-primary text-on-primary text-xs font-telemetry-sm font-semibold hover:bg-primary-container transition-colors">Got it</button>';
    const modal = document.getElementById('studio-modal');
    modal.classList.remove('hidden');
    modal.classList.add('flex');
  };
  window.closeStudioModal = function () {
    const modal = document.getElementById('studio-modal');
    modal.classList.add('hidden');
    modal.classList.remove('flex');
  };
  window.confirmLogout = function () {
    openStudioModal(
      'Sign Out of Framed.',
      'Are you sure you want to end your current studio session?',
      '<button type="button" onclick="closeStudioModal()" class="px-4 py-2 rounded-lg bg-surface-container text-on-surface text-xs font-telemetry-sm font-semibold">Cancel</button>' +
        '<button type="button" onclick="framed.signOut()" class="px-4 py-2 rounded-lg bg-error text-on-error text-xs font-telemetry-sm font-semibold">Sign Out</button>'
    );
  };
  framed.signOut = async function () {
    await sb.auth.signOut();
    location.replace('login.html');
  };

  // ---------- Stats (mastery, streak, XP) ----------
  const dayKey = (d) => new Date(d).toISOString().slice(0, 10);

  async function loadStats(uid) {
    const [mods, prog, att] = await Promise.all([
      sb.from('modules').select('id,title,sort_order').order('sort_order'),
      sb.from('module_progress').select('module_id,percent,completed,updated_at').eq('user_id', uid),
      sb.from('quiz_attempts').select('score,total,created_at').eq('user_id', uid).order('created_at', { ascending: false }),
    ]);
    const modules = mods.data || [];
    const progress = prog.data || [];
    const attempts = att.data || [];

    const progMap = {};
    progress.forEach((p) => (progMap[p.module_id] = p));
    const totalMods = modules.length;
    const doneMods = modules.filter((m) => progMap[m.id] && progMap[m.id].completed).length;
    const sumPct = modules.reduce((a, m) => a + (progMap[m.id] ? (progMap[m.id].completed ? 100 : progMap[m.id].percent) : 0), 0);
    const mastery = totalMods ? Math.round(sumPct / totalMods) : 0;

    let best = null;
    attempts.forEach((a) => {
      if (!best || a.score / a.total > best.score / best.total) best = a;
    });

    // Streak: consecutive days (ending today or yesterday) with any activity
    const days = new Set([...progress.map((p) => dayKey(p.updated_at)), ...attempts.map((a) => dayKey(a.created_at))]);
    let streak = 0;
    const cur = new Date();
    if (!days.has(dayKey(cur))) cur.setDate(cur.getDate() - 1);
    while (days.has(dayKey(cur))) {
      streak++;
      cur.setDate(cur.getDate() - 1);
    }
    const weekAgo = Date.now() - 7 * 864e5;
    const velocity = progress.filter((p) => new Date(p.updated_at).getTime() > weekAgo).length;
    const xp = doneMods * 100 + attempts.reduce((a, x) => a + x.score * 20, 0);
    const ranks = [[80, 'Master Printer'], [50, 'Darkroom Fellow'], [25, 'Apprentice'], [0, 'Newcomer']];
    const rank = ranks.find((r) => mastery >= r[0])[1];

    framed.stats = { modules, progress, progMap, totalMods, doneMods, mastery, attempts, best, streak, velocity, xp, rank };
    return framed.stats;
  }
  framed.refreshStats = async function () {
    await loadStats(framed.user.id);
    const el = document.getElementById('sidebar-mastery');
    if (el) {
      el.textContent = framed.stats.mastery + '%';
      document.getElementById('sidebar-mastery-bar').style.width = framed.stats.mastery + '%';
    }
    return framed.stats;
  };

  // ---------- Shell (sidebar, header, nav, modal) ----------
  const navItems = [
    ['dashboard', 'Dashboard', 'grid_view', 'dashboard.html'],
    ['modules', 'Learning Modules', 'auto_stories', 'modules.html'],
    ['simulator', 'Camera Simulator', 'camera', 'simulator.html'],
    ['compare', 'Photo Compare', 'compare', 'compare.html'],
    ['challenges', 'Daily Challenges', 'timer', 'compare.html#challenges'],
    ['gallery', 'Studio Gallery', 'collections', 'gallery.html'],
    ['quiz', 'Practice Quizzes', 'fact_check', 'quiz.html'],
  ];
  const mobileItems = [
    ['dashboard', 'Home', 'grid_view', 'dashboard.html'],
    ['modules', 'Modules', 'auto_stories', 'modules.html'],
    ['simulator', 'Sim', 'camera', 'simulator.html'],
    ['compare', 'Lab', 'compare', 'compare.html'],
    ['gallery', 'Gallery', 'collections', 'gallery.html'],
    ['quiz', 'Quiz', 'fact_check', 'quiz.html'],
  ];

  function buildShell() {
    const content = document.getElementById('page-content');
    const nav = navItems
      .map(([id, label, icon, href]) => {
        const cls =
          page === id
            ? 'bg-surface-container-lowest text-primary shadow-[0_1px_3px_rgba(17,17,19,0.04)] font-semibold'
            : 'text-on-surface-variant hover:bg-surface-container-high hover:text-on-surface';
        return `<a href="${href}" class="flex items-center gap-space-sm px-space-md py-space-sm rounded-lg transition-all duration-150 ${cls}">
            <span class="material-symbols-outlined text-[20px]">${icon}</span>
            <span class="font-body-md text-body-md">${label}</span></a>`;
      })
      .join('');
    const mobile = mobileItems
      .map(
        ([id, label, icon, href]) => `<a href="${href}" class="flex flex-col items-center text-[10px] font-telemetry-sm ${page === id ? 'text-primary font-semibold' : 'text-on-surface-variant'}">
      <span class="material-symbols-outlined text-[20px]">${icon}</span>${label}</a>`
      )
      .join('');

    const shell = document.createElement('div');
    shell.innerHTML = `
  <aside class="hidden md:flex fixed left-0 top-0 h-screen w-72 bg-surface-container-low border-r border-surface-container-high z-50 flex-col justify-between p-space-md">
    <div class="flex flex-col gap-space-lg">
      <a href="dashboard.html" class="flex flex-col px-space-xs py-space-xs">
        <span class="font-headline-md text-headline-md tracking-tight text-on-surface font-bold leading-none">Framed<span class="text-primary">.</span></span>
        <span class="font-label-caps text-label-caps text-secondary uppercase tracking-widest mt-1">Optics &amp; Arts</span>
      </a>
      <nav class="flex flex-col gap-space-xs">${nav}</nav>
    </div>
    <div class="p-space-md rounded-xl bg-surface-container-lowest border border-surface-container-high flex flex-col gap-space-sm shadow-[0_1px_3px_rgba(17,17,19,0.04)]">
      <div class="flex items-center justify-between gap-2">
        <div class="flex items-center gap-space-sm min-w-0">
          <div id="sidebar-initial" class="w-8 h-8 rounded-full bg-primary-fixed text-on-primary-fixed font-bold text-xs flex items-center justify-center ring-1 ring-surface-container-high shrink-0">?</div>
          <div class="flex flex-col min-w-0">
            <span id="sidebar-name" class="font-body-sm text-body-sm font-semibold text-on-surface truncate">…</span>
            <span id="sidebar-role" class="font-telemetry-sm text-telemetry-sm text-on-surface-variant truncate"></span>
          </div>
        </div>
        <button type="button" onclick="confirmLogout()" title="Sign Out" class="text-on-surface-variant hover:text-error p-space-xs rounded-lg hover:bg-surface-container flex items-center justify-center transition-colors">
          <span class="material-symbols-outlined text-[18px]">logout</span>
        </button>
      </div>
      <div class="flex flex-col gap-space-xs pt-space-xs">
        <div class="flex justify-between items-center">
          <span class="font-label-caps text-label-caps uppercase text-on-surface-variant">Mastery Progress</span>
          <span id="sidebar-mastery" class="font-telemetry-sm text-telemetry-sm font-semibold text-primary">0%</span>
        </div>
        <div class="w-full h-1.5 bg-surface-container rounded-full overflow-hidden">
          <div id="sidebar-mastery-bar" class="h-full bg-primary rounded-full" style="width: 0%"></div>
        </div>
      </div>
    </div>
  </aside>

  <div class="md:pl-72 flex flex-col min-h-screen pb-16 md:pb-0">
    <header class="fixed top-0 left-0 md:left-72 right-0 h-16 bg-surface/85 backdrop-blur-xl border-b border-surface-container-high z-40 px-4 sm:px-gutter-lg flex items-center justify-between shadow-[0_1px_8px_rgba(0,0,0,0.04)]">
      <div class="flex items-center gap-3 flex-1 max-w-md">
        <a href="dashboard.html" class="md:hidden font-headline-sm font-bold text-on-surface shrink-0">Framed<span class="text-primary">.</span></a>
        <form action="modules.html" method="GET" class="hidden sm:flex items-center w-full bg-surface-container-low px-space-md py-space-xs rounded-lg border border-surface-container-high text-on-surface-variant gap-space-sm">
          <span class="material-symbols-outlined text-[18px]">search</span>
          <input name="q" class="bg-transparent border-none outline-none font-body-sm text-body-sm w-full text-on-surface placeholder:text-on-surface-variant" placeholder="Search modules, lenses, exposures..." type="text"/>
        </form>
      </div>
      <div class="flex items-center gap-space-sm sm:gap-space-md">
        <a href="simulator.html" class="flex items-center gap-space-xs px-space-sm sm:px-space-md py-space-xs rounded-lg bg-primary text-on-primary font-body-sm text-body-sm font-medium hover:bg-primary-container transition-colors shadow-sm">
          <span class="material-symbols-outlined text-[18px]">photo_camera</span>
          <span class="hidden sm:inline">Simulator Quick-Launch</span><span class="sm:hidden">Simulator</span>
        </a>
        <button type="button" id="btn-notify" class="relative p-space-xs text-on-surface-variant hover:text-on-surface transition-colors flex items-center justify-center rounded-lg hover:bg-surface-container-high">
          <span class="material-symbols-outlined text-[22px]">notifications</span>
          <span class="absolute top-1.5 right-1.5 w-2 h-2 rounded-full bg-primary"></span>
        </button>
        <button type="button" onclick="confirmLogout()" class="md:hidden text-on-surface-variant hover:text-error p-1" title="Sign Out">
          <span class="material-symbols-outlined text-[20px]">logout</span>
        </button>
      </div>
    </header>
    <main id="main-slot" class="w-full pt-16 bg-surface-container flex-1"></main>
  </div>

  <nav class="md:hidden fixed bottom-0 left-0 right-0 bg-surface-container-low/95 backdrop-blur-md border-t border-surface-container-high z-50 flex justify-around py-2 px-1">${mobile}</nav>

  <div id="studio-modal" class="fixed inset-0 z-[100] hidden items-center justify-center bg-inverse-surface/65 backdrop-blur-sm p-4">
    <div class="bg-surface-container-lowest rounded-2xl border border-surface-container-high shadow-xl max-w-md w-full p-6 flex flex-col gap-4">
      <div class="flex items-center justify-between">
        <h3 id="modal-title" class="font-headline-sm text-on-surface font-semibold">Studio Notice</h3>
        <button type="button" onclick="closeStudioModal()" class="text-on-surface-variant hover:text-on-surface"><span class="material-symbols-outlined">close</span></button>
      </div>
      <div id="modal-body" class="font-body-sm text-on-surface-variant leading-relaxed"></div>
      <div id="modal-actions" class="flex items-center justify-end gap-2 pt-2"></div>
    </div>
  </div>`;
    // move built elements before the page content, then move content into <main>
    while (shell.firstChild) document.body.insertBefore(shell.firstChild, content);
    document.getElementById('main-slot').appendChild(content);
  }

  // ---------- Boot ----------
  framed.ready = new Promise((resolve) => {
    async function boot() {
      const { data } = await sb.auth.getSession();
      if (!data.session) {
        location.replace('login.html');
        return; // never resolves; page stays hidden
      }
      framed.user = data.session.user;
      buildShell();

      const { data: prof } = await sb.from('profiles').select('name,role').eq('id', framed.user.id).maybeSingle();
      const meta = framed.user.user_metadata || {};
      framed.profile = prof || { name: meta.name || framed.user.email.split('@')[0], role: meta.role || 'Student' };

      await loadStats(framed.user.id);
      const s = framed.stats;
      document.getElementById('sidebar-name').textContent = framed.profile.name;
      document.getElementById('sidebar-role').textContent = framed.profile.role;
      document.getElementById('sidebar-initial').textContent = framed.profile.name.charAt(0).toUpperCase();
      document.getElementById('sidebar-mastery').textContent = s.mastery + '%';
      document.getElementById('sidebar-mastery-bar').style.width = s.mastery + '%';
      document.getElementById('btn-notify').onclick = () =>
        openStudioModal(
          'Studio Notifications',
          s.streak
            ? `Your <strong>${s.streak}-day</strong> studio streak is active. You have earned <strong>${s.xp} XP</strong> so far.`
            : 'Complete a module or quiz today to start your studio streak.'
        );
      document.body.style.visibility = 'visible';
      resolve(framed);
    }
    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
    else boot();
  });

  sb.auth.onAuthStateChange((event) => {
    if (event === 'SIGNED_OUT') location.replace('login.html');
  });
})();
