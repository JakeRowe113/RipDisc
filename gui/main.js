/**
 * main.js
 * Standalone cross-platform (Linux & Windows) Electron entry point for RipDisc.
 */
const { app, BrowserWindow, ipcMain, Notification, shell } = require('electron');
const path = require('path');
const fs = require('fs');
const { spawn } = require('child_process');
const { RipJobRunner } = require('./rip-job-runner');

const IS_WIN = process.platform === 'win32';
let mainWindow = null;
let ripJobRunner = null;

// Allow background menu music to fade in immediately on launch
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');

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
  mainWindow.on('closed', () => {
    mainWindow = null;
  });
}

app.whenReady().then(() => {
  ripJobRunner = new RipJobRunner();
  let lastRipActive = false;

  ripJobRunner.on('state', (st) => {
    if (mainWindow && !mainWindow.isDestroyed()) {
      try { mainWindow.webContents.send('rip-disc-state', st); } catch (e) {}
    }
    if (lastRipActive && !st.active && st.done) {
      const wasCancelled = /cancel/i.test(String(st.doneSub || ''));
      if (!wasCancelled && Notification.isSupported()) {
        try {
          new Notification({
            title: st.doneTitle || (st.success ? 'Disc Rip Complete' : 'Disc Rip Failed'),
            body: st.doneSub || (st.success ? 'Added to your library.' : 'Open RipDisc for details.')
          }).show();
        } catch (e) {}
      }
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
  ipcMain.handle('rip-disc-cancel', () => ripJobRunner.cancel());
  ipcMain.handle('rip-disc-clear-done', () => ripJobRunner.clearDone());
  ipcMain.handle('rip-disc-retry-transfer', async (_e, payload = {}) => await ripJobRunner.retryPendingTransfer(payload));
  ipcMain.handle('rip-disc-discard-pending', (_e, payload = {}) => ripJobRunner.discardPendingTransfer(Boolean(payload && payload.cleanTemp)));
  ipcMain.handle('rip-disc-clean-temp', () => ripJobRunner.cleanLastTempDir());

  // Tool install / update (Linux via pkexec helper; Windows opens official download pages)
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
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('before-quit', () => {
  if (ripJobRunner) {
    try { ripJobRunner.cancel(); } catch (e) {}
  }
});

app.on('window-all-closed', () => {
  if (process.platform !== 'darwin') app.quit();
});
