import { createWriteStream, existsSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, delimiter, dirname, join } from 'node:path';
import { pipeline } from 'node:stream/promises';
import { spawnSync } from 'node:child_process';

const requestedVersion = process.env.FLUTTER_VERSION ?? '3.47.5';

function run(command, args, options = {}) {
  const isWindowsBatch =
    process.platform === 'win32' && /\.(bat|cmd)$/i.test(command);
  if (
    isWindowsBatch &&
    args.some((argument) => /[\s&^|<>%!()"]/.test(argument))
  ) {
    throw new Error('Flutter build arguments contain unsupported shell characters.');
  }
  const result = isWindowsBatch
    ? spawnSync(
        process.env.ComSpec ?? 'cmd.exe',
        ['/d', '/c', `call ${basename(command)} ${args.join(' ')}`],
        {
          stdio: 'inherit',
          env: {
            ...process.env,
            PATH: `${dirname(command)}${delimiter}${process.env.PATH ?? ''}`,
          },
          ...options,
        },
      )
    : spawnSync(command, args, { stdio: 'inherit', ...options });
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error(`${command} exited with code ${result.status}.`);
  }
}

function findInstalledFlutter() {
  const root = process.env.FLUTTER_ROOT;
  if (root) {
    const executable = join(root, 'bin', process.platform === 'win32' ? 'flutter.bat' : 'flutter');
    if (!existsSync(executable)) throw new Error('FLUTTER_ROOT does not contain a Flutter SDK.');
    return executable;
  }

  const command = process.platform === 'win32' ? 'where.exe' : 'which';
  const result = spawnSync(command, ['flutter'], { encoding: 'utf8' });
  if (result.status === 0) {
    const executable = result.stdout
      .split(/\r?\n/)
      .map((path) => path.trim())
      .find((path) => /\.(bat|cmd)$/i.test(path));
    if (executable) return executable;
    if (process.platform !== 'win32') return 'flutter';
  }
  return null;
}

async function downloadFlutter() {
  if (process.platform !== 'linux') {
    throw new Error('Flutter is not installed. Set FLUTTER_ROOT to a local SDK.');
  }

  const cacheDirectory = join(tmpdir(), `flutter-${requestedVersion}`);
  const executable = join(cacheDirectory, 'flutter', 'bin', 'flutter');
  if (existsSync(executable)) return executable;

  mkdirSync(cacheDirectory, { recursive: true });
  const archivePath = join(cacheDirectory, 'flutter.tar.xz');
  const archiveUrl =
    `https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${requestedVersion}-stable.tar.xz`;
  const download = await fetch(archiveUrl, { signal: AbortSignal.timeout(120_000) });
  if (!download.ok || !download.body) {
    throw new Error(`Could not download Flutter ${requestedVersion} (HTTP ${download.status}).`);
  }
  await pipeline(download.body, createWriteStream(archivePath));
  run('tar', ['-xf', archivePath, '-C', cacheDirectory]);
  return executable;
}

const flutter = findInstalledFlutter() ?? await downloadFlutter();
const apiBaseUrl = process.env.FLUTTER_API_BASE_URL ?? '';
if (apiBaseUrl) {
  const parsedUrl = new URL(apiBaseUrl);
  if (
    !['http:', 'https:'].includes(parsedUrl.protocol) ||
    parsedUrl.username ||
    parsedUrl.password ||
    parsedUrl.search ||
    parsedUrl.hash ||
    /[\s&^|<>%!()"]/.test(apiBaseUrl)
  ) {
    throw new Error('FLUTTER_API_BASE_URL must be a plain HTTP(S) base URL.');
  }
}
const backendEnabled = process.env.FLUTTER_BACKEND_ENABLED ?? 'true';
if (backendEnabled !== 'true' && backendEnabled !== 'false') {
  throw new Error('FLUTTER_BACKEND_ENABLED must be true or false.');
}
run(flutter, ['pub', 'get']);
run(flutter, [
  'build',
  'web',
  '--release',
  `--dart-define=API_BASE_URL=${apiBaseUrl}`,
  `--dart-define=BACKEND_ENABLED=${backendEnabled}`,
]);
