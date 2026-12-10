import {createServer} from 'node:http';
import {createReadStream} from 'node:fs';
import {readFile, readdir, stat} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {basename, extname, resolve} from 'node:path';
import {fileURLToPath} from 'node:url';
import {pipeline} from 'node:stream/promises';

const root = fileURLToPath(new URL('.', import.meta.url));
const port = Number(process.env.PORT || 4173);
const publicFiles = new Map([
  ['/', 'public/index.html'],
  ['/app.js', 'public/app.js'],
  ['/styles.css', 'public/styles.css'],
  ['/favicon.svg', 'public/favicon.svg'],
]);
const types = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8', '.svg': 'image/svg+xml',
  '.mp4': 'video/mp4', '.m4v': 'video/mp4', '.mov': 'video/quicktime', '.webm': 'video/webm',
  '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png',
  '.webp': 'image/webp', '.avif': 'image/avif', '.gif': 'image/gif',
  '.wav': 'audio/wav', '.mp3': 'audio/mpeg', '.m4a': 'audio/mp4',
  '.aac': 'audio/aac', '.flac': 'audio/flac', '.ogg': 'audio/ogg',
};
const mediaType = (path) => {
  const type = types[extname(path).toLowerCase()];
  return type?.startsWith('video/') || type?.startsWith('audio/') ||
    (type?.startsWith('image/') && type !== 'image/svg+xml') ? type : null;
};

async function jsonFile(name, optional = false) {
  try {
    return JSON.parse(await readFile(resolve(root, name), 'utf8'));
  } catch (error) {
    if (optional && error.code === 'ENOENT') return {};
    throw error;
  }
}

async function scanLibrary(directory, indexedFiles) {
  const discovered = [];
  async function visit(folder) {
    let entries;
    try {
      entries = await readdir(folder, {withFileTypes: true});
    } catch (error) {
      if (error.code === 'ENOENT' || error.code === 'ENOTDIR') return;
      throw error;
    }
    for (const entry of entries) {
      if (entry.name.startsWith('.')) continue;
      const path = resolve(folder, entry.name);
      if (entry.isDirectory()) {
        await visit(path);
      } else if (entry.isFile() && !indexedFiles.has(path)) {
        const type = mediaType(path);
        if (type) {
          const id = 'local-' + createHash('sha256').update(path).digest('hex').slice(0, 20);
          const name = basename(path, extname(path));
          discovered.push({path, asset: {id, media: id, name, kind: type.split('/')[0], source: '本地素材目录', optional: true}});
        }
      }
    }
  }
  await visit(directory);
  return discovered.sort((a, b) => a.path.localeCompare(b.path, 'zh'));
}

async function workspace(includeLibrary = true) {
  const base = await jsonFile('workspace.json');
  const local = await jsonFile('workspace.local.json', true);
  const media = {...base.media, ...local.media};
  const config = {...base, ...local, media};
  if (!includeLibrary) return config;
  const paths = new Set(Object.values(media).filter((value) => typeof value === 'string').map((value) => resolve(root, value)));
  const discovered = await scanLibrary(resolve(root, config.libraryDir ?? 'media/library'), paths);
  for (const item of discovered) media[item.asset.media] = item.path;
  return {...config, assets: [...config.assets, ...discovered.map((item) => item.asset)]};
}

async function mediaFile(files, key) {
  if (!Object.hasOwn(files, key) || typeof files[key] !== 'string') return null;
  const path = resolve(root, files[key]);
  const type = mediaType(path);
  if (!type) return null;
  try {
    const metadata = await stat(path);
    return metadata.isFile() && metadata.size > 0 ? {path, type, metadata} : null;
  } catch (error) {
    if (error.code === 'ENOENT' || error.code === 'ENOTDIR' || error.code === 'EACCES') return null;
    throw error;
  }
}

function json(res, req, status, value) {
  const body = JSON.stringify(value);
  res.writeHead(status, {'Content-Type': 'application/json; charset=utf-8', 'Content-Length': Buffer.byteLength(body)});
  res.end(req.method === 'HEAD' ? undefined : body);
}

function byteRange(header, size) {
  const match = /^bytes=(\d*)-(\d*)$/.exec(header);
  if (!match || (!match[1] && !match[2])) return null;
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]));
  const end = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1;
  return Number.isSafeInteger(start) && Number.isSafeInteger(end) && start <= end && start < size ? {start, end} : null;
}

async function serveFile(req, res, {path, type, metadata}) {
  const headers = {'Content-Type': type, 'Accept-Ranges': 'bytes'};
  const size = metadata.size;
  const requested = req.headers.range;
  const bytes = requested ? byteRange(requested, size) : undefined;
  if (requested && !bytes) {
    res.writeHead(416, {'Content-Range': 'bytes */' + size});
    return res.end();
  }
  if (bytes) headers['Content-Range'] = 'bytes ' + bytes.start + '-' + bytes.end + '/' + size;
  headers['Content-Length'] = bytes ? bytes.end - bytes.start + 1 : size;
  res.writeHead(bytes ? 206 : 200, headers);
  if (req.method === 'HEAD' || size === 0) return res.end();
  await pipeline(createReadStream(path, bytes), res);
}

const server = createServer(async (req, res) => {
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Cross-Origin-Resource-Policy', 'same-origin');
  res.setHeader('Cache-Control', 'no-cache');
  if (!/^(localhost|127\.0\.0\.1)(:\d+)?$/.test(req.headers.host || '') || req.headers['sec-fetch-site'] === 'cross-site' && req.headers['sec-fetch-mode'] !== 'navigate') {
    return json(res, req, 403, {message: '此工作台使用本机地址。'});
  }
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.setHeader('Allow', 'GET, HEAD');
    return json(res, req, 405, {message: '此工作台仅供浏览。'});
  }
  try {
    const path = new URL(req.url, 'http://localhost').pathname;
    const file = publicFiles.get(path);
    if (file) {
      const diskPath = resolve(root, file);
      return await serveFile(req, res, {path: diskPath, type: types[extname(file)], metadata: await stat(diskPath)});
    }
    if (path === '/api/workspace') {
      const {project, assets, shots, media} = await workspace();
      const keys = new Set([project?.preview, project?.poster]);
      for (const shot of shots) {
        keys.add(shot.preview);
        keys.add(shot.poster);
      }
      for (const asset of assets) {
        keys.add(asset.media);
        keys.add(asset.poster);
      }
      const available = await Promise.all([...keys].filter(Boolean).map(async (key) => {
        const mediaRecord = await mediaFile(media, key);
        if (!mediaRecord) return [key, null];
        const {metadata, type} = mediaRecord;
        return [key, {url: '/media/' + encodeURIComponent(key) + '?v=' + Math.round(metadata.mtimeMs), type}];
      }));
      const files = Object.fromEntries(available);
      return json(res, req, 200, {
        project, files, shots,
        assets: assets.filter((asset) => !asset.optional || files[asset.media]),
      });
    }
    if (path.startsWith('/media/')) {
      let key;
      try {
        key = decodeURIComponent(path.slice('/media/'.length));
      } catch {
        return json(res, req, 400, {message: '素材标识无效。'});
      }
      const {media} = await workspace(key.startsWith('local-'));
      const record = await mediaFile(media, key);
      if (record) return await serveFile(req, res, record);
    }
    json(res, req, 404, {message: '未找到这个文件。'});
  } catch (error) {
    if (error.code !== 'ERR_STREAM_PREMATURE_CLOSE') console.error(error.message);
    if (!res.headersSent) json(res, req, 500, {message: '工作台读取失败，请检查项目清单。'});
    else res.destroy();
  }
});

server.listen(port, '127.0.0.1', () => console.log('Coding Cut  http://127.0.0.1:' + server.address().port));
