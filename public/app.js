const $ = (selector) => document.querySelector(selector);
const icons = {
  film: '<rect x="3" y="4.5" width="18" height="15" rx="2"/><path d="M7 5v14m10-14v14M3 10h4m-4 4h4m10-4h4m-4 4h4"/>',
  search: '<circle cx="10.8" cy="10.8" r="6.4"/><path d="m16 16 4 4"/>',
  play: '<path fill="currentColor" stroke="none" d="M8 4.8v14.4a.8.8 0 0 0 1.2.7l11-7.2a.8.8 0 0 0 0-1.4l-11-7.2a.8.8 0 0 0-1.2.7Z"/>',
  pause: '<path d="M9 5v14m6-14v14" stroke-width="2.8"/>',
  expand: '<path d="M8.5 4H4v4.5m11.5-4.5H20v4.5m0 7V20h-4.5M4 15.5V20h4.5"/>',
  volume: '<path d="M11 5 6 9H3v6h3l5 4V5Zm4 4a4 4 0 0 1 0 6m2-8a7 7 0 0 1 0 10"/>',
  mute: '<path d="M11 5 6 9H3v6h3l5 4V5Zm5 4 5 6m0-6-5 6"/>',
  image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="9" r="1.2"/><path d="m5 17 5-4 3 2 3-4 3 6"/>',
  audio: '<path d="M3 12h2m2-4v8m3-11v14m3-10v6m3-8v10m3-5h2"/>',
  effect: '<path d="M12 3v4m0 10v4M3 12h4m10 0h4m-8.7-2.7 3-3m-7.5 9.5 3-3m-3-6.5 3 3m2.7 2.5 3 3"/>',
  chevron: '<path d="m9 6 6 6-6 6"/>',
  close: '<path d="m6 6 12 12M18 6 6 18"/>',
  shot: '<rect x="4" y="5" width="16" height="14" rx="2"/><path d="M8 10h8m-8 4h5"/>',
};
const kinds = new Map([['all','全部'], ['video','视频'], ['image','图片'], ['audio','音频'], ['effect','动效']]);
const statuses = {
  approved: '已通过', rendered: '已渲染', storyboard: '已分镜',
  unknown: '待确认', missing: '文件待核实',
};

const video = $('#project-video');
const player = $('#player');
const seek = $('#player-seek');
const play = $('#player-play');
const mute = $('#player-mute');
const fullscreen = $('#player-fullscreen');
const overlay = $('#overlay-play');
const playerEmpty = $('#player-empty');
const dialog = $('#asset-dialog');
const assetList = $('#asset-list');
const shotList = $('#shot-list');
let data;
let signature = '';
let selectedKind = 'all';
let activeShotId = null;
let currentClip;
let currentSource = '';

function node(tag, className, text) {
  const entry = document.createElement(tag);
  if (className) entry.className = className;
  if (text != null) entry.textContent = text;
  return entry;
}

function icon(name) {
  const holder = document.createElement('span');
  holder.dataset.icon = name;
  holder.setAttribute('aria-hidden', 'true');
  setIcon(holder, name);
  return holder;
}

function setIcon(holder, name) {
  holder.innerHTML = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.65" stroke-linecap="round" stroke-linejoin="round">' + (icons[name] || icons.film) + '</svg>';
}

for (const holder of document.querySelectorAll('[data-icon]')) setIcon(holder, holder.dataset.icon);

function seconds(value) {
  if (!Number.isFinite(value)) return '00:00';
  const n = Math.max(0, Math.floor(value + 0.0001));
  const h = Math.floor(n / 3600);
  const m = Math.floor(n / 60) % 60;
  return (h ? String(h).padStart(2, '0') + ':' : '') + String(m).padStart(2, '0') + ':' + String(n % 60).padStart(2, '0');
}

function media(id, prefix) {
  const file = data?.files?.[id];
  return file?.type && (!prefix || file.type.startsWith(prefix + '/')) ? file : null;
}

function renderFilters() {
  const wrapper = $('#filters');
  const buttons = [];
  for (const [id, label] of kinds) {
    const button = node('button', 'filter', label);
    button.type = 'button';
    button.dataset.kind = id;
    button.setAttribute('aria-pressed', String(selectedKind === id));
    button.addEventListener('click', () => {
      selectedKind = id;
      for (const f of buttons) f.setAttribute('aria-pressed', String(f.dataset.kind === id));
      renderAssets();
    });
    buttons.push(button);
  }
  wrapper.replaceChildren(...buttons);
}

function assetDuration(asset) {
  if (Number.isFinite(asset.start) && Number.isFinite(asset.end) && asset.end > asset.start) return asset.end - asset.start;
  return Number.isFinite(asset.duration) && asset.duration > 0 ? asset.duration : null;
}

function renderAssets() {
  if (!data) return;
  const query = $('#asset-search').value.trim().toLocaleLowerCase();
  const matches = data.assets.filter((asset) => (selectedKind === 'all' || asset.kind === selectedKind) &&
    (!query || [asset.name, asset.description, asset.source].join(' ').toLocaleLowerCase().includes(query)));
  $('#asset-count').textContent = matches.length === data.assets.length ? data.assets.length + ' 项' : matches.length + ' / ' + data.assets.length + ' 项';
  const assets = matches.map((asset) => {
    const row = node('button', 'asset-button');
    row.type = 'button';
    row.setAttribute('aria-label', '预览 ' + asset.name);
    row.addEventListener('click', () => openAsset(asset));
    const thumb = node('span', 'asset-thumb');
    const poster = media(asset.poster, 'image') || (asset.kind === 'image' ? media(asset.media, 'image') : null);
    thumb.append(icon(asset.kind === 'video' ? 'film' : asset.kind));
    if (poster) {
      const image = node('img');
      image.src = poster.url;
      image.alt = '';
      image.loading = 'lazy';
      image.addEventListener('load', () => thumb.classList.add('with-image'));
      thumb.append(image);
    }
    const text = node('span');
    const time = assetDuration(asset);
    const details = [kinds.get(asset.kind) || '素材', time === null ? null : seconds(time),
      asset.used ? (data.project?.kind === 'demo' ? '样片已用' : '本期已用') : null,
      media(asset.media) ? null : '文件待核实'].filter(Boolean);
    text.append(node('span', 'asset-name', asset.name), node('span', 'asset-sub', details.join(' · ')));
    const end = node('span', 'asset-end');
    end.append(icon('chevron'));
    row.append(thumb, text, end);
    return row;
  });
  assetList.replaceChildren(...(assets.length ? assets : [node('p', 'notice', query ? '没有找到匹配的素材。' : '这个分类还没有素材。')]));
}

function openAsset(asset) {
  const file = media(asset.media);
  const poster = media(asset.poster, 'image');
  const preview = $('#asset-dialog-preview');
  const detail = $('#asset-dialog-detail');
  video.pause();
  $('#asset-dialog-title').textContent = asset.name;
  $('#asset-dialog-kind').textContent = kinds.get(asset.kind) || '素材';
  preview.replaceChildren();
  detail.replaceChildren();
  if (!file) {
    preview.append(node('p', 'notice', '暂时找不到这个素材文件。'));
  } else if (file.type.startsWith('image/')) {
    const image = node('img');
    image.alt = asset.name;
    image.src = file.url;
    preview.append(image);
  } else {
    const player = node(file.type.startsWith('audio/') ? 'audio' : 'video');
    player.controls = true;
    player.preload = 'metadata';
    player.setAttribute('aria-label', asset.name);
    if (player.tagName === 'VIDEO') {
      player.playsInline = true;
      if (poster) player.poster = poster.url;
    }
    if (assetDuration(asset) !== null && Number.isFinite(asset.start) && Number.isFinite(asset.end)) {
      const start = Math.max(0, asset.start);
      const end = asset.end;
      const seekToStart = () => {
        if (player.currentTime < start || player.currentTime >= end) player.currentTime = start;
      };
      player.addEventListener('loadedmetadata', seekToStart);
      player.addEventListener('play', seekToStart);
      player.addEventListener('timeupdate', () => {
        if (player.currentTime >= end && !player.paused) player.pause();
      });
    }
    player.src = file.url;
    player.addEventListener('error', () => preview.replaceChildren(node('p', 'notice', '此浏览器无法预览这个文件。')));
    preview.append(player);
  }
  if (asset.description) detail.append(node('p', '', asset.description));
  const info = [asset.source, asset.license].filter(Boolean);
  if (info.length) detail.append(node('p', 'muted', info.join(' · ')));
  dialog.showModal();
}

dialog.addEventListener('close', () => {
  const preview = $('#asset-dialog-preview');
  preview.querySelector('video, audio')?.pause();
  preview.replaceChildren();
});

function mergeRanges(ranges) {
  const sorted = ranges.filter((range) => Array.isArray(range) && Number.isFinite(range[0]) && Number.isFinite(range[1]) && range[0] >= 0 && range[1] > range[0])
    .map((range) => [range[0], range[1]]).sort((a, b) => a[0] - b[0]);
  const merged = [];
  for (const range of sorted) {
    const last = merged.at(-1);
    if (last && range[0] <= last[1]) last[1] = Math.max(last[1], range[1]);
    else merged.push(range);
  }
  return merged;
}

function mainCoverage() {
  return media(data.project?.preview, 'video') ? mergeRanges(data.project.coverage || []) : [];
}

function clipFor(shot) {
  return media(shot.preview, 'video') ? {id: shot.id, source: shot.preview, poster: shot.poster, offset: shot.start} : null;
}

function hasMainShot(shot, coverage) {
  return coverage.some(([start, end]) => start <= shot.start && end >= shot.end);
}

function availableShots() {
  const coverage = mainCoverage();
  return data.shots.map((shot) => {
    const rendered = hasMainShot(shot, coverage) || Boolean(clipFor(shot));
    const status = shot.status === 'rendered' && !rendered ? 'missing' : shot.status;
    return {...shot, rendered, status};
  });
}

function mountPlayer(clip, position) {
  const file = media(clip?.source, 'video');
  const src = file?.url || '';
  currentClip = clip;
  if (currentSource !== src) {
    currentSource = src;
    video.pause();
    if (src) video.src = src;
    else video.removeAttribute('src');
    video.load();
  }
  const poster = media(clip?.poster, 'image');
  if (poster) video.poster = poster.url;
  else video.removeAttribute('poster');
  if (Number.isFinite(position) && src) {
    const go = () => { if (currentSource === src) video.currentTime = Math.max(0, Math.min(video.duration, position)); };
    if (video.readyState >= 1) go();
    else video.addEventListener('loadedmetadata', go, {once: true});
  }
  togglePlayer(Boolean(src), src ? '' : '暂无可播放样片');
}

function togglePlayer(ready, message) {
  for (const control of [play, seek, mute, fullscreen]) control.disabled = !ready;
  overlay.hidden = !ready || !video.paused;
  playerEmpty.hidden = ready;
  $('#player-message').textContent = message;
  updatePlayback();
}

function mainClip() {
  const project = data.project || {};
  if (!media(project.preview, 'video')) return null;
  return {id: null, source: project.preview, poster: project.poster, offset: project.previewStart || 0};
}

function selectShot(shot) {
  const main = mainClip();
  if (main && hasMainShot(shot, mainCoverage())) {
    mountPlayer(main, shot.start - main.offset);
  } else {
    const clip = clipFor(shot);
    if (clip) mountPlayer(clip, 0);
  }
}

function renderProgress() {
  const shots = availableShots();
  const duration = Number(data.project?.duration) || Math.max(0, ...shots.map((shot) => shot.end || 0));
  const coverage = mergeRanges([...mainCoverage(), ...shots.filter(clipFor).map((shot) => [shot.start, shot.end])]);
  const summary = $('#progress-summary');
  const renderedCount = shots.filter((shot) => shot.rendered).length;
  summary.textContent = shots.length ? renderedCount + ' / ' + shots.length + ' 个镜头可播放' : '';
  $('#progress-empty').hidden = shots.length > 0 || coverage.length > 0;
  $('#progress-chart').hidden = duration <= 0 || (shots.length === 0 && coverage.length === 0);
  const ranges = shots.length ? shots : coverage.map(([start, end]) => ({start, end, status: 'rendered'}));
  $('#shot-track').replaceChildren(...ranges.map((shot) => {
    const segment = node('span', 'track-segment ' + (shot.status || 'unknown'));
    segment.style.left = Math.min(100, (shot.start / duration) * 100) + '%';
    segment.style.width = Math.max(0, Math.min(duration - shot.start, shot.end - shot.start) / duration * 100) + '%';
    segment.title = [shot.name, seconds(shot.start) + '–' + seconds(shot.end), statuses[shot.status]].filter(Boolean).join(' · ');
    return segment;
  }));
  const ticks = duration > 0 ? [0, .25, .5, .75, 1].map((point) => node('span', '', seconds(duration * point))) : [];
  $('#timeline-ticks').replaceChildren(...ticks);
  $('#progress-caption').textContent = coverage.length ? '可播放范围 ' + coverage.map(([start, end]) => seconds(start) + '–' + seconds(end)).join('、') : '暂无可播放范围';
  shotList.replaceChildren(...shots.map((shot) => {
    const row = node('button', 'shot-row');
    row.type = 'button';
    row.dataset.shot = shot.id;
    row.dataset.start = shot.start;
    row.dataset.end = shot.end;
    row.disabled = !shot.rendered;
    row.addEventListener('click', () => selectShot(shot));
    const mark = node('span', 'shot-mark');
    mark.append(icon(shot.rendered ? 'play' : 'shot'));
    const copy = node('span');
    copy.append(node('span', 'shot-name', shot.name), node('span', 'shot-time', seconds(shot.start) + '–' + seconds(shot.end)));
    row.append(mark, copy, node('span', 'tag shot-state' + (shot.status === 'approved' ? ' dark' : ''), statuses[shot.status] || statuses.unknown));
    return row;
  }));
  activeShotId = null;
  updatePlayback();
}

function updatePlayback() {
  const at = video.currentTime || 0;
  const duration = Number.isFinite(video.duration) ? video.duration : 0;
  $('#player-time').replaceChildren(document.createTextNode(seconds(at) + ' '), node('span', '', '/'), document.createTextNode(' ' + seconds(duration)));
  seek.max = duration || 1;
  seek.value = at;
  seek.style.setProperty('--played', (duration ? (at / duration) * 100 : 0) + '%');
  overlay.hidden = play.disabled || !video.paused;
  play.setAttribute('aria-label', video.paused ? '播放' : '暂停');
  setIcon(play.firstElementChild, video.paused ? 'play' : 'pause');
  const projectTime = at + (currentClip?.offset || 0);
  let selected = null;
  if (!play.disabled) {
    selected = [...shotList.querySelectorAll('.shot-row')].find((row) => projectTime >= Number(row.dataset.start) && projectTime < Number(row.dataset.end));
  }
  const id = selected?.dataset.shot || null;
  if (id !== activeShotId) {
    shotList.querySelector('.is-active')?.classList.remove('is-active');
    selected?.classList.add('is-active');
    activeShotId = id;
  }
}

function renderWorkspace() {
  const project = data.project || {};
  $('#project-title').textContent = project.title || '当前项目';
  const badge = $('#project-kind');
  badge.textContent = project.kind === 'demo' ? '模板演示' : (project.version || '当前项目');
  badge.hidden = false;
  $('#project-format').textContent = [project.resolution, project.fps ? project.fps + ' fps' : null].filter(Boolean).join(' · ');
  const preferred = currentClip?.id ? data.shots.find((shot) => shot.id === currentClip.id) : null;
  const fallback = data.shots.find((shot) => clipFor(shot));
  mountPlayer(preferred && clipFor(preferred) || mainClip() || fallback && clipFor(fallback));
  renderAssets();
  renderProgress();
}

async function refresh() {
  const status = $('#connection');
  try {
    const result = await fetch('/api/workspace', {cache: 'no-store'});
    if (!result.ok) throw new Error('配置读取失败');
    const next = await result.json();
    const nextSignature = JSON.stringify(next);
    if (nextSignature !== signature) {
      data = next;
      signature = nextSignature;
      renderWorkspace();
    }
    status.lastChild.textContent = '本地预览';
    status.classList.remove('is-stale');
  } catch {
    status.lastChild.textContent = '读取失败';
    status.classList.add('is-stale');
    if (!data) {
      $('#project-title').textContent = '无法读取项目';
      assetList.replaceChildren(node('p', 'notice', '暂时无法读取素材库。'));
      togglePlayer(false, '请检查项目清单');
    }
  }
}

async function togglePlayback() {
  if (!video.paused) return video.pause();
  if (video.ended) video.currentTime = 0;
  try {
    await video.play();
  } catch (error) {
    if (error.name === 'NotSupportedError') togglePlayer(false, '此浏览器无法播放当前视频');
  }
}

play.addEventListener('click', togglePlayback);
overlay.addEventListener('click', togglePlayback);
video.addEventListener('click', togglePlayback);
for (const event of ['timeupdate', 'pause', 'play', 'ended', 'loadedmetadata']) video.addEventListener(event, updatePlayback);
video.addEventListener('error', () => togglePlayer(false, '当前视频无法加载'));
seek.addEventListener('input', () => { if (Number.isFinite(video.duration)) video.currentTime = Number(seek.value); });
mute.addEventListener('click', () => {
  video.muted = !video.muted;
  mute.setAttribute('aria-label', video.muted ? '取消静音' : '静音');
  setIcon(mute.firstElementChild, video.muted ? 'mute' : 'volume');
});
fullscreen.addEventListener('click', () => {
  const operation = document.fullscreenElement ? document.exitFullscreen() : player.requestFullscreen?.();
  operation?.catch(() => {});
});
$('#asset-search').addEventListener('input', renderAssets);
window.addEventListener('focus', refresh);
setInterval(refresh, 15000);
renderFilters();
refresh();
