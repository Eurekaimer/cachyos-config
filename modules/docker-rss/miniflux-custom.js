(() => {
  // Trusted-Types-safe native RSS preview + custom date-range archive viewer for Miniflux 2.3+.
  // Zero innerHTML / DOMParser usage; zero AI summarization; preserves unread status.

  function fetchEntryDocument(url) {
    return new Promise((resolve, reject) => {
      const xhr = new XMLHttpRequest();
      xhr.open('GET', url.href, true);
      xhr.responseType = 'document';
      xhr.timeout = 15000;
      xhr.onload = () => {
        if (xhr.status < 200 || xhr.status >= 300) {
          reject(new Error(`HTTP ${xhr.status}`));
          return;
        }
        if (xhr.responseURL) {
          const finalUrl = new URL(xhr.responseURL);
          if (finalUrl.origin !== location.origin) {
            reject(new Error('Unexpected redirect'));
            return;
          }
        }
        if (!xhr.response) {
          reject(new Error('Empty document'));
          return;
        }
        resolve(xhr.response);
      };
      xhr.onerror = () => reject(new Error('Network error'));
      xhr.ontimeout = () => reject(new Error('Timeout'));
      xhr.send();
    });
  }

  function extractPreviewText(doc) {
    const content = doc.querySelector('.entry-content');
    if (!content) return null;
    const clone = content.cloneNode(true);
    clone.querySelectorAll('script, style, noscript, [hidden]').forEach(n => n.remove());
    clone.querySelectorAll('p, li, br, pre, h1, h2, h3, h4, blockquote, div, tr').forEach(n => n.after('\n'));
    clone.querySelectorAll('a, span, td, th').forEach(n => n.after(' '));
    const text = clone.textContent
      .replace(/[^\S\n]+/g, ' ')
      .replace(/ *\n\s*/g, '\n')
      .replace(/\n{3,}/g, '\n\n')
      .trim();
    if (!text) return '（该条目暂无正文文本，可点击标题查看原内容或媒体。）';
    return text.length > 1200 ? text.slice(0, 1200) + '…' : text;
  }

  function createPreviewDrawer(entryUrl) {
    const drawer = document.createElement('details');
    drawer.className = 'rss-preview';

    const label = document.createElement('summary');
    label.textContent = '预览';
    label.title = '展开原生内容预览（快捷键 i）';

    const body = document.createElement('div');
    body.className = 'rss-preview-body';
    body.dir = 'auto';
    body.setAttribute('aria-live', 'polite');

    const textEl = document.createElement('div');
    const footer = document.createElement('div');
    footer.className = 'rss-preview-footer';
    const openFull = document.createElement('a');
    openFull.href = entryUrl.href;
    openFull.textContent = '阅读全文 →';
    footer.append(openFull);

    body.append(textEl, footer);
    drawer.append(label, body);

    let loaded = false;
    let pending = false;

    drawer.addEventListener('toggle', async () => {
      if (!drawer.open || loaded || pending) return;
      pending = true;
      textEl.textContent = '正在加载预览…';
      try {
        const doc = await fetchEntryDocument(entryUrl);
        const excerpt = extractPreviewText(doc);
        if (excerpt === null) throw new Error('Missing entry content');
        textEl.textContent = excerpt;
        loaded = true;
      } catch {
        textEl.textContent = '预览加载失败，可重新展开重试或点击标题阅读全文。';
      } finally {
        pending = false;
      }
    });

    return drawer;
  }

  function installPreviews(root = document) {
    for (const item of root.querySelectorAll('article.item[data-id]')) {
      const link = item.querySelector('.item-title a[href]');
      if (!link || item.querySelector('.rss-preview')) continue;
      const url = new URL(link.href);
      if (url.origin !== location.origin || !url.pathname.endsWith(`/entry/${item.dataset.id}`)) continue;
      item.append(createPreviewDrawer(url));
    }

    if (!document.documentElement.dataset.rssPreviewKeybound) {
      document.documentElement.dataset.rssPreviewKeybound = '1';
      document.addEventListener('keydown', (e) => {
        if (e.key !== 'i' || e.ctrlKey || e.metaKey || e.altKey || e.shiftKey) return;
        const tag = (e.target && e.target.tagName || '').toLowerCase();
        if (tag === 'input' || tag === 'textarea' || tag === 'select' || (e.target && e.target.isContentEditable)) return;
        const current = document.querySelector('article.item.current-item details.rss-preview');
        if (!current) return;
        e.preventDefault();
        e.stopPropagation();
        current.open = !current.open;
      }, true);
    }
  }

  function fmtDate(d) {
    const y = d.getFullYear();
    const m = String(d.getMonth() + 1).padStart(2, '0');
    const day = String(d.getDate()).padStart(2, '0');
    return `${y}-${m}-${day}`;
  }

  function parseDateBoundary(dateStr, endOfDay) {
    if (!dateStr) return null;
    const parts = dateStr.split('-').map(Number);
    if (parts.length !== 3 || parts.some(Number.isNaN)) return null;
    const d = endOfDay
      ? new Date(parts[0], parts[1] - 1, parts[2], 23, 59, 59)
      : new Date(parts[0], parts[1] - 1, parts[2], 0, 0, 0);
    return Math.floor(d.getTime() / 1000);
  }

  function installTimelineFilter() {
    const path = location.pathname;
    if (path !== '/unread' && path !== '/history') return;
    if (document.querySelector('.rss-timeline-bar')) return;

    const main = document.querySelector('main');
    const header = document.querySelector('.page-header');
    if (!main || !header) return;

    const bar = document.createElement('details');
    bar.className = 'rss-timeline-bar';
    if (path === '/history') bar.open = true;

    const summary = document.createElement('summary');
    summary.textContent = path === '/unread'
      ? '时间线：未读仅保留近 3 个月新文章 · 按时间范围查看更早历史'
      : '按时间区域浏览文章（支持自由选择任意起止日期）';

    const panel = document.createElement('div');
    panel.className = 'rss-timeline-panel';

    const presetRow = document.createElement('div');
    presetRow.className = 'rss-timeline-row';

    const customRow = document.createElement('div');
    customRow.className = 'rss-timeline-row';

    const startInput = document.createElement('input');
    startInput.type = 'date';
    startInput.className = 'rss-timeline-input';
    startInput.setAttribute('aria-label', '开始日期');

    const sep = document.createElement('span');
    sep.textContent = '至';

    const endInput = document.createElement('input');
    endInput.type = 'date';
    endInput.className = 'rss-timeline-input';
    endInput.setAttribute('aria-label', '结束日期');

    const catSelect = document.createElement('select');
    catSelect.className = 'rss-timeline-select';
    catSelect.setAttribute('aria-label', '按分类筛选');
    const allOpt = document.createElement('option');
    allOpt.value = '';
    allOpt.textContent = '全部分类';
    catSelect.append(allOpt);

    const applyBtn = document.createElement('button');
    applyBtn.type = 'button';
    applyBtn.className = 'rss-timeline-btn';
    applyBtn.textContent = '按时间查看';

    const resetBtn = document.createElement('button');
    resetBtn.type = 'button';
    resetBtn.className = 'rss-timeline-btn';
    resetBtn.textContent = '返回默认列表';
    resetBtn.hidden = true;

    const meta = document.createElement('div');
    meta.className = 'rss-timeline-meta';

    const resultsBox = document.createElement('section');
    resultsBox.className = 'rss-archive-results';
    resultsBox.hidden = true;

    customRow.append(startInput, sep, endInput, catSelect, applyBtn, resetBtn);
    panel.append(presetRow, customRow, meta);
    bar.append(summary, panel);

    header.after(bar);
    main.prepend(resultsBox);

    // Populate categories from read-only endpoint
    fetch('/api/archive-categories', { mode: 'same-origin' })
      .then(r => (r.ok ? r.json() : []))
      .then(cats => {
        if (!Array.isArray(cats)) return;
        for (const c of cats) {
          if (!c || !c.id || c.title === 'All') continue;
          const opt = document.createElement('option');
          opt.value = String(c.id);
          opt.textContent = c.title;
          catSelect.append(opt);
        }
      })
      .catch(() => {});

    const PAGE_SIZE = 30;
    let currentOffset = 0;

    function toggleNativeList(showNative) {
      for (const el of main.querySelectorAll('.items, .pagination, .alert, p.alert')) {
        if (resultsBox.contains(el)) continue;
        el.hidden = !showNative;
      }
      resultsBox.hidden = showNative;
      resetBtn.hidden = showNative;
    }

    function renderEntryCard(entry) {
      const art = document.createElement('article');
      art.className = 'item entry-item';
      art.dataset.id = String(entry.id);

      const h2 = document.createElement('h2');
      h2.className = 'item-title';
      const entryHref = entry.status === 'unread'
        ? `${location.origin}/unread/entry/${entry.id}`
        : `${location.origin}/history/entry/${entry.id}`;
      const a = document.createElement('a');
      a.href = entryHref;
      a.textContent = entry.title || '（无标题）';
      h2.append(a);

      if (entry.feed && entry.feed.category && entry.feed.category.title) {
        const cat = document.createElement('span');
        cat.className = 'category';
        cat.style.marginLeft = '8px';
        cat.textContent = entry.feed.category.title;
        h2.append(cat);
      }

      const statusBadge = document.createElement('span');
      statusBadge.className = 'rss-archive-badge';
      statusBadge.textContent = entry.status === 'unread' ? '未读' : '已归档';
      h2.append(statusBadge);

      const metaLine = document.createElement('div');
      metaLine.className = 'item-meta';
      const pub = entry.published_at ? fmtDate(new Date(entry.published_at)) : '';
      const feedTitle = (entry.feed && entry.feed.title) || '';
      const info = document.createElement('span');
      info.textContent = `${feedTitle}${feedTitle && pub ? ' · ' : ''}${pub}`;
      metaLine.append(info);

      if (entry.url && /^https?:\/\//i.test(entry.url)) {
        const sepDot = document.createElement('span');
        sepDot.textContent = ' · ';
        const ext = document.createElement('a');
        ext.href = entry.url;
        ext.target = '_blank';
        ext.rel = 'noopener noreferrer';
        ext.textContent = '原文链接';
        metaLine.append(sepDot, ext);
      }

      art.append(h2, metaLine, createPreviewDrawer(new URL(entryHref)));
      return art;
    }

    async function runQuery(offset = 0) {
      currentOffset = offset;
      const afterTs = parseDateBoundary(startInput.value, false);
      const beforeTs = parseDateBoundary(endInput.value, true);

      const params = new URLSearchParams({
        order: 'published_at',
        direction: 'desc',
        limit: String(PAGE_SIZE),
        offset: String(offset),
      });
      if (afterTs !== null) params.set('published_after', String(afterTs));
      if (beforeTs !== null) params.set('published_before', String(beforeTs));
      if (catSelect.value) params.set('category_id', catSelect.value);

      toggleNativeList(false);
      meta.textContent = '正在按时间范围查询…';
      resultsBox.replaceChildren();

      try {
        const resp = await fetch(`/api/archive-entries?${params.toString()}`, { mode: 'same-origin' });
        if (!resp.ok) throw new Error(`HTTP ${resp.status}`);
        const data = await resp.json();
        const total = Number(data.total || 0);
        const list = Array.isArray(data.entries) ? data.entries : [];

        const rangeLabel = `${startInput.value || '最早'} ~ ${endInput.value || '今天'}`;
        const pageNum = Math.floor(offset / PAGE_SIZE) + 1;
        const totalPages = Math.max(1, Math.ceil(total / PAGE_SIZE));
        meta.textContent = `时间范围：${rangeLabel} · 共 ${total} 篇（第 ${pageNum} / ${totalPages} 页）`;

        if (list.length === 0) {
          const empty = document.createElement('p');
          empty.textContent = '该时间范围内没有匹配的文章，可尝试放宽起止日期。';
          resultsBox.append(empty);
          return;
        }

        for (const entry of list) {
          resultsBox.append(renderEntryCard(entry));
        }

        if (total > PAGE_SIZE) {
          const pager = document.createElement('div');
          pager.className = 'rss-archive-pager';

          const prevBtn = document.createElement('button');
          prevBtn.type = 'button';
          prevBtn.className = 'rss-timeline-btn';
          prevBtn.textContent = '← 上一页';
          prevBtn.disabled = offset <= 0;
          prevBtn.addEventListener('click', () => runQuery(Math.max(0, offset - PAGE_SIZE)));

          const nextBtn = document.createElement('button');
          nextBtn.type = 'button';
          nextBtn.className = 'rss-timeline-btn';
          nextBtn.textContent = '下一页 →';
          nextBtn.disabled = offset + PAGE_SIZE >= total;
          nextBtn.addEventListener('click', () => runQuery(offset + PAGE_SIZE));

          pager.append(prevBtn, nextBtn);
          resultsBox.append(pager);
        }
      } catch {
        meta.textContent = '按时间查询失败，请刷新页面重试。';
      }
    }

    const now = new Date();
    const daysAgo = (n) => new Date(now.getTime() - n * 86400000);
    const presets = [
      { label: '近 30 天', start: fmtDate(daysAgo(30)), end: fmtDate(now) },
      { label: '近 3 个月', start: fmtDate(daysAgo(90)), end: fmtDate(now) },
      { label: '3~6 个月前', start: fmtDate(daysAgo(180)), end: fmtDate(daysAgo(91)) },
      { label: '6~12 个月前', start: fmtDate(daysAgo(365)), end: fmtDate(daysAgo(181)) },
      { label: '1 年以前', start: '', end: fmtDate(daysAgo(366)) },
    ];

    const presetBtns = [];
    for (const p of presets) {
      const btn = document.createElement('button');
      btn.type = 'button';
      btn.className = 'rss-timeline-btn';
      btn.textContent = p.label;
      btn.addEventListener('click', () => {
        presetBtns.forEach(b => b.classList.remove('is-active'));
        btn.classList.add('is-active');
        startInput.value = p.start;
        endInput.value = p.end;
        runQuery(0);
      });
      presetBtns.push(btn);
      presetRow.append(btn);
    }

    applyBtn.addEventListener('click', () => {
      presetBtns.forEach(b => b.classList.remove('is-active'));
      runQuery(0);
    });

    resetBtn.addEventListener('click', () => {
      presetBtns.forEach(b => b.classList.remove('is-active'));
      meta.textContent = '';
      resultsBox.replaceChildren();
      toggleNativeList(true);
    });
  }

  function boot() {
    installPreviews();
    installTimelineFilter();
  }

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot, { once: true });
  else boot();
})();
