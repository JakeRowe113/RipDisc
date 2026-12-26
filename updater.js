/**
 * updater.js
 * Cross-platform (Linux & Windows) GitHub OTA updater for standalone RipDisc.
 * Checks JakeRowe113/RipDisc (branch: main) via GitHub API / raw package.json
 * and applies updates via `git pull` (or zip download fallback if git is absent).
 */
const fs = require('fs');
const os = require('os');
const path = require('path');
const https = require('https');
const { execFile } = require('child_process');

const DEFAULT_REPO = 'JakeRowe113/RipDisc';
const DEFAULT_BRANCH = 'main';

function runCmd(bin, args, cwd, timeout = 30000) {
  return new Promise((resolve) => {
    const env = Object.assign({}, process.env, { GIT_TERMINAL_PROMPT: '0' });
    execFile(bin, args, { cwd, env, timeout, windowsHide: true, maxBuffer: 8 * 1024 * 1024 }, (err, stdout, stderr) => {
      resolve({
        ok: !err,
        stdout: (stdout || '').toString().trim(),
        stderr: (stderr || '').toString().trim()
      });
    });
  });
}

function fetchHttps(url, redirectsLeft = 4, asBuffer = false) {
  return new Promise((resolve, reject) => {
    const req = https.get(url, {
      headers: {
        'User-Agent': 'RipDisc-Updater/2.9',
        'Accept': 'application/json, */*'
      }
    }, (res) => {
      if ([301, 302, 303, 307, 308].includes(res.statusCode) && res.headers.location && redirectsLeft > 0) {
        res.resume();
        fetchHttps(new URL(res.headers.location, url).toString(), redirectsLeft - 1, asBuffer).then(resolve, reject);
        return;
      }
      if (res.statusCode < 200 || res.statusCode >= 300) {
        res.resume();
        reject(new Error(`HTTP ${res.statusCode}`));
        return;
      }
      const chunks = [];
      res.on('data', chunk => chunks.push(chunk));
      res.on('end', () => {
        const buf = Buffer.concat(chunks);
        resolve(asBuffer ? buf : buf.toString('utf8'));
      });
    });
    req.setTimeout(15000, () => {
      req.destroy();
      reject(new Error('Request timed out'));
    });
    req.on('error', reject);
  });
}

function compareSemver(a, b) {
  const pa = String(a || '').replace(/^v/i, '').split('.').map(n => parseInt(n, 10) || 0);
  const pb = String(b || '').replace(/^v/i, '').split('.').map(n => parseInt(n, 10) || 0);
  const len = Math.max(pa.length, pb.length, 3);
  for (let i = 0; i < len; i++) {
    const diff = (pa[i] || 0) - (pb[i] || 0);
    if (diff !== 0) return diff;
  }
  return 0;
}

function getLocalVersion(appDir) {
  try {
    const pkg = JSON.parse(fs.readFileSync(path.join(appDir, 'package.json'), 'utf8'));
    return pkg.version || '0.0.0';
  } catch (e) {
    return '0.0.0';
  }
}

async function detectRepoAndBranch(appDir) {
  let repo = DEFAULT_REPO;
  let branch = DEFAULT_BRANCH;
  const remoteRes = await runCmd('git', ['remote', 'get-url', 'origin'], appDir, 4000);
  if (remoteRes.ok && remoteRes.stdout) {
    const m = remoteRes.stdout.match(/github\.com[:/]([^/]+\/[^/]+?)(?:\.git)?$/i);
    if (m) repo = m[1];
  }
  const brRes = await runCmd('git', ['branch', '--show-current'], appDir, 4000);
  if (brRes.ok && brRes.stdout) branch = brRes.stdout;
  return { repo, branch };
}

async function checkForUpdate(appDir) {
  const currentVersion = getLocalVersion(appDir);
  const { repo, branch } = await detectRepoAndBranch(appDir);

  let latestVersion = currentVersion;
  let remoteSha = '';
  let commitMessage = '';
  let localSha = '';
  let behindCount = 0;

  let fetchedViaHttp = false;
  try {
    const pkgRaw = await fetchHttps(`https://raw.githubusercontent.com/${repo}/${branch}/package.json?t=${Date.now()}`);
    const remotePkg = JSON.parse(pkgRaw);
    if (remotePkg && remotePkg.version) latestVersion = remotePkg.version;
    fetchedViaHttp = true;
  } catch (err) {
    // May be a private repo or package.json not pushed yet — fall back to git below
  }

  if (fetchedViaHttp) {
    try {
      const commitRaw = await fetchHttps(`https://api.github.com/repos/${repo}/commits/${encodeURIComponent(branch)}`);
      const commitData = JSON.parse(commitRaw);
      remoteSha = (commitData && commitData.sha) ? commitData.sha.slice(0, 7) : '';
      commitMessage = (commitData && commitData.commit && commitData.commit.message)
        ? commitData.commit.message.split('\n')[0].trim()
        : '';
    } catch (e) {}
  }

  const hasGitDir = fs.existsSync(path.join(appDir, '.git'));
  let fetchedViaGit = false;
  if (hasGitDir) {
    const headRes = await runCmd('git', ['rev-parse', '--short=7', 'HEAD'], appDir, 4000);
    if (headRes.ok) localSha = headRes.stdout;
    const fetchRes = await runCmd('git', ['fetch', 'origin', branch], appDir, 15000);
    if (fetchRes.ok) {
      fetchedViaGit = true;
      const cntRes = await runCmd('git', ['rev-list', '--count', `HEAD..origin/${branch}`], appDir, 4000);
      if (cntRes.ok) behindCount = parseInt(cntRes.stdout, 10) || 0;
      if (!remoteSha) {
        const rSha = await runCmd('git', ['rev-parse', '--short=7', `origin/${branch}`], appDir, 4000);
        if (rSha.ok) remoteSha = rSha.stdout;
      }
      if (!commitMessage) {
        const cMsg = await runCmd('git', ['log', '-1', '--pretty=%s', `origin/${branch}`], appDir, 4000);
        if (cMsg.ok) commitMessage = cMsg.stdout;
      }
      if (!fetchedViaHttp) {
        const showPkg = await runCmd('git', ['show', `origin/${branch}:package.json`], appDir, 4000);
        if (showPkg.ok && showPkg.stdout) {
          try {
            const rp = JSON.parse(showPkg.stdout);
            if (rp && rp.version) latestVersion = rp.version;
          } catch (e) {}
        }
      }
    }
  }

  if (!fetchedViaHttp && !fetchedViaGit) {
    return {
      ok: false,
      repo,
      branch,
      currentVersion,
      latestVersion: currentVersion,
      updateAvailable: false,
      message: `Could not reach ${repo} on GitHub (check internet or push package.json to ${branch}).`
    };
  }

  const versionNewer = compareSemver(latestVersion, currentVersion) > 0;
  const shaDifferent = Boolean(remoteSha && localSha && remoteSha !== localSha && behindCount > 0);
  const updateAvailable = versionNewer || shaDifferent;

  return {
    ok: true,
    repo,
    branch,
    currentVersion,
    latestVersion,
    localSha,
    remoteSha,
    behindCount,
    commitMessage,
    updateAvailable,
    message: updateAvailable
      ? `Update available: v${latestVersion}${remoteSha ? ` (${remoteSha})` : ''}`
      : `Up to date (v${currentVersion})`
  };
}

function copyDirRecursive(srcDir, destDir, skipNames = new Set()) {
  fs.mkdirSync(destDir, { recursive: true });
  for (const entry of fs.readdirSync(srcDir, { withFileTypes: true })) {
    if (skipNames.has(entry.name)) continue;
    const srcPath = path.join(srcDir, entry.name);
    const destPath = path.join(destDir, entry.name);
    if (entry.isDirectory()) {
      copyDirRecursive(srcPath, destPath, skipNames);
    } else if (entry.isFile()) {
      fs.copyFileSync(srcPath, destPath);
    }
  }
}

async function applyUpdate(appDir) {
  const { repo, branch } = await detectRepoAndBranch(appDir);
  const hasGitDir = fs.existsSync(path.join(appDir, '.git'));

  // Preferred path: git fetch + reset --hard (preserves untracked local files like music/, makemkv key.txt)
  if (hasGitDir) {
    const gitCheck = await runCmd('git', ['--version'], appDir, 3000);
    if (gitCheck.ok) {
      const fRes = await runCmd('git', ['fetch', 'origin', branch], appDir, 30000);
      if (!fRes.ok) {
        return { ok: false, message: `git fetch failed: ${fRes.stderr || fRes.stdout}` };
      }
      const rRes = await runCmd('git', ['reset', '--hard', `origin/${branch}`], appDir, 15000);
      if (!rRes.ok) {
        return { ok: false, message: `git reset failed: ${rRes.stderr || rRes.stdout}` };
      }
      if (process.platform !== 'win32') {
        try {
          fs.chmodSync(path.join(appDir, 'launch-linux.sh'), 0o755);
          fs.chmodSync(path.join(appDir, 'rip-disc-helper.sh'), 0o755);
        } catch (e) {}
      }
      return {
        ok: true,
        method: 'git',
        newVersion: getLocalVersion(appDir),
        message: `Updated to v${getLocalVersion(appDir)} via git.`
      };
    }
  }

  // Fallback path (e.g. Windows without git): download GitHub branch zip and extract over appDir
  const tmpBase = fs.mkdtempSync(path.join(os.tmpdir(), 'ripdisc-update-'));
  const zipPath = path.join(tmpBase, 'update.zip');
  const extractDir = path.join(tmpBase, 'extracted');
  try {
    const zipBuf = await fetchHttps(`https://github.com/${repo}/archive/refs/heads/${encodeURIComponent(branch)}.zip`, 5, true);
    fs.writeFileSync(zipPath, zipBuf);
    fs.mkdirSync(extractDir, { recursive: true });

    let extRes;
    if (process.platform === 'win32') {
      extRes = await runCmd('powershell.exe', [
        '-NoProfile', '-Command',
        `Expand-Archive -LiteralPath '${zipPath}' -DestinationPath '${extractDir}' -Force`
      ], tmpBase, 30000);
    } else {
      extRes = await runCmd('unzip', ['-qo', zipPath, '-d', extractDir], tmpBase, 30000);
    }
    if (!extRes.ok) {
      throw new Error(extRes.stderr || 'Failed to extract update archive.');
    }

    const dirs = fs.readdirSync(extractDir, { withFileTypes: true }).filter(d => d.isDirectory());
    if (dirs.length === 0) throw new Error('Extracted update archive is empty.');
    const sourceRoot = path.join(extractDir, dirs[0].name);

    copyDirRecursive(sourceRoot, appDir, new Set(['.git', 'node_modules', 'dll', 'makemkv key.txt']));
    if (process.platform !== 'win32') {
      try {
        fs.chmodSync(path.join(appDir, 'launch-linux.sh'), 0o755);
        fs.chmodSync(path.join(appDir, 'rip-disc-helper.sh'), 0o755);
      } catch (e) {}
    }

    return {
      ok: true,
      method: 'zip',
      newVersion: getLocalVersion(appDir),
      message: `Updated to v${getLocalVersion(appDir)} from GitHub archive.`
    };
  } catch (err) {
    return { ok: false, message: err.message || 'Failed to apply GitHub update.' };
  } finally {
    try { fs.rmSync(tmpBase, { recursive: true, force: true }); } catch (e) {}
  }
}

module.exports = { checkForUpdate, applyUpdate, getLocalVersion };
