/**
 * three-players.js
 *
 * Multiplayer scenario: opens three separate browser windows and signs in to
 * each with a different email account. The windows are left open, signed in
 * and on the home screen, so you can continue the multiplayer test manually.
 *
 *   Window 1 → petros@mailinator.com
 *   Window 2 → giannis@mailinator.com
 *   Window 3 → kostas@mailinator.com
 *
 * Prerequisites:
 *   1. Flutter web server running in PROFILE mode on port 3000:
 *        flutter run --profile -d web-server --web-port 3000
 *      (Profile mode, not debug: debug mode loads too slowly.)
 *
 *   2. The three accounts exist in the Firebase project the app talks to.
 *      With `useEmulators = false` in lib/main.dart that is the real project.
 *
 *   3. Dependencies installed (first time only, in the e2e/ directory):
 *        npm install
 *        npm run install:browsers
 *
 * Run (from the e2e/ directory):
 *   npm run three-players
 *
 * Options (environment variables):
 *   APP_URL=http://localhost:5000   app address (default http://localhost:3000)
 *   PASSWORD=...                    password of the three accounts (required;
 *                                   read from e2e/.env, which git ignores)
 *
 * Press Ctrl+C when you are done.
 */

const path = require('path');
const fs = require('fs');
const { chromium } = require('playwright');

// e2e/.env holds PASSWORD. It is ignored by git: the repository is public.
const ENV_FILE = path.join(__dirname, '..', '.env');
if (fs.existsSync(ENV_FILE)) process.loadEnvFile(ENV_FILE);

const APP_URL = process.env.APP_URL || 'http://localhost:3000';
const PASSWORD = process.env.PASSWORD;
if (!PASSWORD) {
  console.error('Put the password of the three test accounts in e2e/.env:');
  console.error('  PASSWORD=...');
  process.exit(1);
}

const PLAYERS = [
  { name: 'Petros', email: 'petros@mailinator.com', password: PASSWORD },
  { name: 'Giannis', email: 'giannis@mailinator.com', password: PASSWORD },
  { name: 'Kostas', email: 'kostas@mailinator.com', password: PASSWORD },
];

// How long to wait for individual elements (covers boot + render + Firebase init)
const ELEMENT_TIMEOUT_MS = 120_000;

// Window layout: side-by-side, 430×720 viewport each (fits the game keyboard).
const VIEWPORT = { width: 430, height: 720 };
const WIN_WIDTH = 460;  // viewport + Chrome borders
const WIN_HEIGHT = 820; // viewport + Chrome tab/address bar

// Labels in English and Greek (Greek builds use --dart-define=DICTIONARY=greek).
const LABELS = {
  signIn: ['Sign In', 'Σύνδεση'],
  playAsGuest: ['Play as Guest', 'Παίξε ως Επισκέπτης'],
  newGame: ['New Game', 'Νέο Παιχνίδι'],
  email: ['Email'],
  password: ['Password', 'Κωδικός'],
  loginErrors: [
    'No account found', 'Incorrect password', 'Invalid email', 'Authentication failed',
    'Δεν βρέθηκε λογαριασμός', 'Λανθασμένος κωδικός', 'Μη έγκυρη διεύθυνση', 'Αποτυχία σύνδεσης',
  ],
};

// ─────────────────────────────────────────────────────────────────────────────
// Helpers
// ─────────────────────────────────────────────────────────────────────────────

function log(player, msg) {
  const tag = player ? `[${player.padEnd(7)}]` : '[setup  ]';
  console.log(`  ${tag} ${msg}`);
}

function escapeRegex(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** Regex that matches an element whose whole text is one of the labels. */
function exactText(labels) {
  return new RegExp(`^\\s*(${labels.map(escapeRegex).join('|')})\\s*$`, 'i');
}

/** Flutter semantic button whose text is exactly one of the labels. */
function btn(page, labels) {
  return page.locator('flt-semantics[role="button"]').filter({ hasText: exactText(labels) });
}

async function waitForBtn(page, labels) {
  const locator = btn(page, labels).last();
  await locator.waitFor({ timeout: ELEMENT_TIMEOUT_MS });
  return locator;
}

/** Move + resize a browser window via the Chrome DevTools Protocol. */
async function positionWindow(page, left, top, width, height) {
  const session = await page.context().newCDPSession(page);
  try {
    const { windowId } = await session.send('Browser.getWindowForTarget');
    await session.send('Browser.setWindowBounds', {
      windowId,
      bounds: { left, top, width, height },
    });
  } finally {
    await session.detach();
  }
}

/**
 * Turn on Flutter web's semantics overlay, which is the only way to reach the
 * UI through the DOM (the app itself is drawn on a <canvas>).
 */
async function enableSemantics(page, player) {
  log(player, 'Waiting for Flutter to initialise…');
  await page.locator('flt-semantics-placeholder').waitFor({ timeout: ELEMENT_TIMEOUT_MS });

  // The placeholder is off-screen; move it into view so it can be clicked.
  await page.evaluate(() => {
    const el = document.querySelector('flt-semantics-placeholder');
    if (el) {
      el.style.cssText = [
        'position:fixed!important',
        'top:0!important',
        'left:0!important',
        'width:100px!important',
        'height:100px!important',
        'z-index:999999!important',
        'opacity:0.01!important',
      ].join(';');
    }
  });
  await page.locator('flt-semantics-placeholder').click({ timeout: 5000 });

  await page.locator('flt-semantics[role="button"]').first().waitFor({ timeout: ELEMENT_TIMEOUT_MS });
  log(player, 'Semantics enabled');
}

/**
 * Find a text field on the auth screen. Prefers a match on the field's label;
 * falls back to position (email is the 1st field, password the 2nd).
 */
async function textField(page, labels, index) {
  const inputs = page.locator('flt-semantics input, flt-semantics textarea');
  await inputs.first().waitFor({ timeout: ELEMENT_TIMEOUT_MS });

  for (const label of labels) {
    const byLabel = page.locator(
      `flt-semantics input[aria-label*="${label}" i], flt-semantics textarea[aria-label*="${label}" i]`
    );
    if (await byLabel.count() === 1) return byLabel;
  }
  return inputs.nth(index);
}

async function typeInto(page, field, text) {
  await field.click();
  await page.waitForTimeout(200); // let Flutter attach its text editing host
  await page.keyboard.type(text, { delay: 20 });
}

// ─────────────────────────────────────────────────────────────────────────────
// Per-player flow
// ─────────────────────────────────────────────────────────────────────────────

async function signInWithEmail(page, player) {
  const { name, email, password } = player;

  log(name, 'Opening Sign In screen…');
  await (await waitForBtn(page, LABELS.signIn)).click();

  // "Play as Guest" only exists on the auth screen, so it marks arrival there.
  await waitForBtn(page, LABELS.playAsGuest);

  log(name, `Entering ${email}`);
  await typeInto(page, await textField(page, LABELS.email, 0), email);
  await typeInto(page, await textField(page, LABELS.password, 1), password);

  log(name, 'Submitting…');
  await (await waitForBtn(page, LABELS.signIn)).click();

  // Wait for either the home screen (success) or an error message.
  const home = btn(page, LABELS.newGame).first();
  const error = page
    .locator('flt-semantics')
    .filter({ hasText: new RegExp(LABELS.loginErrors.map(escapeRegex).join('|'), 'i') })
    .last();

  const outcome = await Promise.race([
    home.waitFor({ timeout: ELEMENT_TIMEOUT_MS }).then(() => 'ok'),
    error.waitFor({ timeout: ELEMENT_TIMEOUT_MS }).then(() => 'error'),
  ]);

  if (outcome === 'error') {
    const message = (await error.textContent())?.trim();
    throw new Error(`${name} (${email}) could not sign in: ${message}`);
  }
  log(name, 'Signed in — home screen ready');
}

// ─────────────────────────────────────────────────────────────────────────────
// Main
// ─────────────────────────────────────────────────────────────────────────────

async function main() {
  console.log('\n═══════════════════════════════════════════════');
  console.log('   CallMyWord — 3-Player Scenario');
  console.log('═══════════════════════════════════════════════\n');
  console.log(`  App URL  : ${APP_URL}`);
  PLAYERS.forEach((p, i) => console.log(`  Window ${i + 1} : ${p.email}`));
  console.log('  Press Ctrl+C when you are done testing.\n');

  const browser = await chromium.launch({
    headless: false,
    // WebGL flags help CanvasKit render correctly
    args: ['--use-gl=angle', '--enable-webgl', '--ignore-gpu-blocklist'],
  });

  // One isolated context per player = independent Firebase auth sessions.
  const pages = await Promise.all(
    PLAYERS.map(async () => (await browser.newContext({ viewport: VIEWPORT })).newPage())
  );

  // Forward the app's presence / friends diagnostics to this terminal.
  const DIAGNOSTIC = /RTDB|presence|FRIENDS-DEBUG|error/i;
  pages.forEach((page, i) => {
    const name = PLAYERS[i].name;
    page.on('console', (msg) => {
      const text = msg.text();
      if (DIAGNOSTIC.test(text)) log(name, `console: ${text}`);
    });
    page.on('pageerror', (err) => log(name, `page error: ${err.message}`));
  });

  log(null, 'Loading app in all windows…');
  await Promise.all(
    pages.map((page) => page.goto(APP_URL, { waitUntil: 'domcontentloaded', timeout: 90_000 }))
  );

  await Promise.all(
    pages.map((page, i) => positionWindow(page, i * WIN_WIDTH, 0, WIN_WIDTH, WIN_HEIGHT))
  );
  log(null, 'Windows positioned side-by-side');
  console.log();

  log(null, 'Activating Flutter semantics overlay…');
  for (let i = 0; i < PLAYERS.length; i++) {
    await enableSemantics(pages[i], PLAYERS[i].name);
  }
  console.log();

  // Sign in one at a time: typing goes to the focused window, so doing this
  // in parallel could mix up keystrokes.
  log(null, 'Signing in…');
  for (let i = 0; i < PLAYERS.length; i++) {
    await pages[i].bringToFront();
    await signInWithEmail(pages[i], PLAYERS[i]);
  }

  console.log('\n✅  All three players are signed in.');

  const screenshotsDir = path.join(__dirname, '..', 'screenshots');
  fs.mkdirSync(screenshotsDir, { recursive: true });
  await pages[0].waitForTimeout(1500);
  await Promise.all(
    pages.map((page, i) =>
      page.screenshot({ path: path.join(screenshotsDir, `three-players-${PLAYERS[i].name.toLowerCase()}.png`) })
    )
  );
  console.log('  Screenshots saved to e2e/screenshots/');
  console.log('  Windows are open — continue testing manually.');
  console.log('  Press Ctrl+C to quit.\n');

  // Keep the browser windows alive until Ctrl+C
  await new Promise(() => {});
}

process.on('SIGINT', () => {
  console.log('\n\nBye!\n');
  process.exit(0);
});

main().catch((err) => {
  console.error('\n❌  Error:', err.message);
  process.exit(1);
});
