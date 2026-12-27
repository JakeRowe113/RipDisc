/**
 * main.js
 * Standalone cross-platform (Linux & Windows) Electron entry point for RipDisc.
 * Supports single-instance reopen and close-to-tray while a rip is active.
 */
const { app, BrowserWindow, ipcMain, Notification, Tray, Menu, nativeImage, dialog, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const { spawn } = require('child_process');
const { RipJobRunner } = require('./rip-job-runner');
const updater = require('./updater');

const IS_WIN = process.platform === 'win32';
let mainWindow = null;
let ripJobRunner = null;
let tray = null;
let isQuitting = false;
let notifiedTrayOnce = false;

// Allow background menu music to fade in immediately on launch
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

// Single-instance lock: launching RipDisc again brings the hidden/minimized window back
const gotLock = app.requestSingleInstanceLock();
if (!gotLock) {
  app.quit();
} else {
  app.on('second-instance', () => {
    showMainWindow();
  });
}

function showMainWindow() {
  if (!mainWindow || mainWindow.isDestroyed()) {
    createWindow();
    return;
  }
  if (mainWindow.isMinimized()) mainWindow.restore();
  mainWindow.show();
  mainWindow.focus();
}

function createTrayIcon() {
  // Generate a crisp 22x22 SVG-based tray icon (or load RipDisc.svg)
  try {
    const svgPath = path.join(__dirname, 'RipDisc.svg');
    if (fs.existsSync(svgPath)) {
      const img = nativeImage.createFromPath(svgPath);
      if (!img.isEmpty()) return img.resize({ width: 22, height: 22 });
    }
  } catch (e) {}
  return nativeImage.createEmpty();
}

function updateTrayMenu(state = null) {
  if (!tray || tray.isDestroyed()) return;
  const st = state || (ripJobRunner ? ripJobRunner.getState() : null);
  const statusLabel = (st && st.active)
    ? `${st.stepTitle || 'Ripping'} — ${Number(st.pct || 0).toFixed(0)}%`
    : 'Idle';
  try { tray.setToolTip(`RipDisc (${statusLabel})`); } catch (e) {}
  const menu = Menu.buildFromTemplate([
    { label: `RipDisc — ${statusLabel}`, enabled: false },
    { type: 'separator' },
    { label: 'Show RipDisc', click: () => showMainWindow() },
    {
      label: (st && st.active) ? 'Quit & Cancel Rip' : 'Quit RipDisc',
      click: async () => {
        const active = ripJobRunner && ripJobRunner.getState().active;
        if (active) {
          const res = await dialog.showMessageBox({
            type: 'warning',
            buttons: ['Keep Ripping', 'Cancel Rip & Quit'],
            defaultId: 0,
            cancelId: 0,
            title: 'Rip in Progress',
            message: 'A disc rip is currently running.',
            detail: 'Quitting now will cancel the active rip.'
          });
          if (res.response !== 1) return;
        }
        isQuitting = true;
        app.quit();
      }
    }
  ]);
  tray.setContextMenu(menu);
}

function ensureTray() {
  if (tray && !tray.isDestroyed()) return tray;
  try {
    tray = new Tray(createTrayIcon());
    tray.on('click', () => showMainWindow());
    tray.on('double-click', () => showMainWindow());
    updateTrayMenu();
  } catch (e) {
    tray = null;
  }
  return tray;
}

function destroyTray() {
  if (tray && !tray.isDestroyed()) {
    try { tray.destroy(); } catch (e) {}
  }
  tray = null;
}

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 1200,
    height: 800,
    minWidth: 860,
    minHeight: 620,
    title: 'RipDisc',
    backgroundColor: '#070709',
    autoHideMenuBar: true,
    icon: path.join(__dirname, 'RipDisc.svg'),
    webPreferences: {
      nodeIntegration: true,
      contextIsolation: false
    }
  });

  mainWindow.loadFile(path.join(__dirname, 'index.html'));

  // If a rip is active when the user clicks Close, hide to tray instead of killing the rip
  mainWindow.on('close', (event) => {
    const active = Boolean(ripJobRunner && ripJobRunner.getState().active);
    if (!isQuitting && active) {
      event.preventDefault();
      ensureTray();
      updateTrayMenu();
      mainWindow.hide();
      if (!notifiedTrayOnce && Notification.isSupported()) {
        notifiedTrayOnce = true;
        try {
          new Notification({
            title: 'RipDisc running in background',
            body: 'Your rip is still running. Reopen RipDisc from the tray icon or app menu anytime.'
          }).show();
        } catch (e) {}
      }
    }
  });

  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

app.whenReady().then(() => {
  if (!gotLock) return;

  ripJobRunner = new RipJobRunner();
  let lastRipActive = false;

  ripJobRunner.on('state', (st) => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      try { mainWindow.webContents.send('rip-disc-state', st); } catch (e) {}
    }
    if (tray && !tray.isDestroyed()) {
      updateTrayMenu(st);
    }
    if (lastRipActive && !st.active && st.done) {
      notifiedTrayOnce = false;
      const wasCancelled = /cancel/i.test(String(st.doneSub || ''));
      if (!wasCancelled && Notification.isSupported()) {
        try {
          const n = new Notification({
            title: st.doneTitle || (st.success ? 'Disc Rip Complete' : 'Disc Rip Failed'),
            body: st.doneSub || (st.success ? 'Added to your library.' : 'Open RipDisc for details.')
          });
          n.on('click', () => showMainWindow());
          n.show();
        } catch (e) {}
      }
      // If window was hidden in tray and rip finished, bring window back or keep tray clean
      if (mainWindow && !mainWindow.isDestroyed() && !mainWindow.isVisible()) {
        showMainWindow();
      }
      destroyTray();
    }
    lastRipActive = Boolean(st.active);
  });

  ipcMain.handle('rip-disc-get-state', () => ripJobRunner.getState());
  ipcMain.handle('rip-disc-tools', async () => await ripJobRunner.detectTools());
  ipcMain.handle('rip-disc-hw-info', async () => await ripJobRunner.detectHardwareProfile());
  ipcMain.handle('rip-disc-drive-info', async () => await ripJobRunner.detectOpticalDrive());
  ipcMain.handle('rip-disc-free-space', async (_e, targetPath) => await ripJobRunner.getFreeSpaceStr(targetPath));
  ipcMain.handle('rip-disc-eject', async () => ({ ok: await ripJobRunner.ejectDisc() }));
  ipcMain.handle('rip-disc-scan-titles', async (_e, payload = {}) => await ripJobRunner.scanDiscTitles(payload));
  ipcMain.handle('rip-disc-start', async (_e, payload = {}) => await ripJobRunner.start(payload));
  ipcMain.handle('rip-disc-queue-next', (_e, payload = {}) => ripJobRunner.queueNext(payload));
  ipcMain.handle('rip-disc-clear-queue', (_e, id = null) => ripJobRunner.clearQueue(id));
  ipcMain.handle('rip-disc-cancel', () => ripJobRunner.cancel());
  ipcMain.handle('rip-disc-clear-done', () => ripJobRunner.clearDone());
  ipcMain.handle('rip-disc-retry-transfer', async (_e, payload = {}) => await ripJobRunner.retryPendingTransfer(payload));
  ipcMain.handle('rip-disc-discard-pending', (_e, payload = {}) => ripJobRunner.discardPendingTransfer(Boolean(payload && payload.cleanTemp)));
  ipcMain.handle('rip-disc-scan-recoverable', (_e, baseTempDirs = []) => ripJobRunner.scanRecoverableJobs(baseTempDirs));
  ipcMain.handle('rip-disc-recover-job', async (_e, payload = {}) => await ripJobRunner.recoverFailedJob(payload));
  ipcMain.handle('rip-disc-discard-failed', (_e, payload = {}) => ripJobRunner.discardFailedJob(payload));
  ipcMain.handle('rip-disc-clean-temp', () => ripJobRunner.cleanLastTempDir());
  ipcMain.handle('rip-disc-list-logs', () => ripJobRunner.listLogs());
  ipcMain.handle('rip-disc-read-log', (_e, filename) => ripJobRunner.readLog(filename));
  ipcMain.handle('rip-disc-open-logs-dir', async () => {
    const dir = ripJobRunner.getLogsDir();
    const errMsg = await shell.openPath(dir);
    return { ok: !errMsg, logsDir: dir, message: errMsg || '' };
  });

  // GitHub OTA Updater
  ipcMain.handle('rip-disc-check-update', async () => await updater.checkForUpdate(__dirname));
  ipcMain.handle('rip-disc-apply-update', async () => {
    if (ripJobRunner && ripJobRunner.getState().active) {
      return { ok: false, message: 'Cannot update while a disc rip is active. Wait for the rip to finish first.' };
    }
    return await updater.applyUpdate(__dirname);
  });
  ipcMain.handle('rip-disc-relaunch', () => {
    isQuitting = true;
    app.relaunch();
    app.exit(0);
  });

  ipcMain.handle('rip-disc-install-tool', async (_e, action = 'install-all') => {
    if (IS_WIN) {
      if (action === 'install-makemkv' || action === 'install-all') {
        shell.openExternal('https://www.makemkv.com/download/');
      }
      if (action === 'install-handbrake' || action === 'install-all') {
        shell.openExternal('https://handbrake.fr/downloads2.php');
      }
      return { ok: true, output: 'Opened official download page(s) in your browser. Install MakeMKV / HandBrakeCLI and click Refresh.' };
    }

    const helper = path.join(__dirname, 'rip-disc-helper.sh');
    if (!fs.existsSync(helper)) {
      return { ok: false, message: 'rip-disc-helper.sh not found.' };
    }
    return new Promise((resolve) => {
      const child = spawn('pkexec', ['bash', helper, String(action)], { stdio: ['ignore', 'pipe', 'pipe'] });
      let out = '';
      child.stdout.on('data', d => { out += d.toString('utf8'); });
      child.stderr.on('data', d => { out += d.toString('utf8'); });
      child.on('error', err => resolve({ ok: false, message: err.message, output: out }));
      child.on('close', code => resolve({ ok: code === 0, output: out, message: code === 0 ? 'Done' : `Exited with code ${code}` }));
    });
  });

  createWindow();

  app.on('activate', () => {
    showMainWindow();
  });
});

app.on('before-quit', () => {
  isQuitting = true;
  destroyTray();
  if (ripJobRunner) {
    try { ripJobRunner.cancel(); } catch (e) {}
  }
});

app.on('window-all-closed', () => {
  const active = Boolean(ripJobRunner && ripJobRunner.getState().active);
  if (!active && process.platform !== 'darwin') {
    app.quit();
  }
});
