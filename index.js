// Minimal main process — just enough for electron-builder to package a valid app.
const { app, BrowserWindow } = require('electron');

app.whenReady().then(() => {
  new BrowserWindow({ show: false });
  setTimeout(() => app.quit(), 300);
});
