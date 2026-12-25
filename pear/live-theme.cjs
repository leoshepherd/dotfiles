// Loaded into Pear Desktop by the launcher next to this file. Pear only reads
// its theme when the page loads, so this applies the Caelestia theme again
// whenever the file changes, without a reload that would stop the music.
const fs = require('fs');
const path = require('path');
const { app } = require('electron');

const state = process.env.XDG_STATE_HOME || path.join(app.getPath('home'), '.local/state');
const theme = path.join(state, 'caelestia/theme/pear-desktop.css');
const pages = new Map(); // web contents -> key of the CSS inserted last

function isMusicPage(contents) {
  return !contents.isDestroyed() && URL.parse(contents.getURL())?.hostname === 'music.youtube.com';
}

async function applyTheme() {
  const css = await fs.promises.readFile(theme, 'utf-8');
  for (const [contents, oldKey] of pages) {
    if (!isMusicPage(contents)) continue;
    // Insert before removing, so the page never flashes without a theme
    pages.set(contents, await contents.insertCSS(css));
    if (oldKey) await contents.removeInsertedCSS(oldKey);
  }
}

app.on('web-contents-created', (_event, contents) => {
  pages.set(contents, null);
  // Loading a page drops inserted CSS, and Pear then inserts the current theme
  contents.on('did-navigate', () => pages.set(contents, null));
  contents.once('destroyed', () => pages.delete(contents));
});

// Watch the folder, as Caelestia replaces the file instead of writing to it
let timer;
try {
  fs.watch(path.dirname(theme), (_event, name) => {
    if (name !== path.basename(theme)) return;
    clearTimeout(timer);
    timer = setTimeout(() => {
      applyTheme().catch((error) => console.warn('[live-theme]', error.message));
    }, 100);
  });
} catch (error) {
  console.warn('[live-theme] not watching the theme:', error.message);
}
