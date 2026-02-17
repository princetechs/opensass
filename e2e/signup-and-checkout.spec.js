// @ts-check
const { test, expect } = require('@playwright/test');

/**
 * E2E Tests: Landing Page → Signup → Project → Checkout
 *
 * Run:  npx playwright test e2e/signup-and-checkout.spec.js
 *
 * Env vars:
 *   BASE_URL          - default: https://1mins.in
 *   TEST_LOGIN_EMAIL  - existing confirmed user email (for auth tests)
 *   TEST_LOGIN_PASSWORD - password for above user
 */

/** Helper: expand the hidden email signup form */
async function expandEmailForm(page) {
  const toggle = page.getByText('sign up with email', { exact: false });
  if (await toggle.isVisible()) {
    await toggle.click();
    await page.waitForTimeout(500);
  }
}

/** Helper: fill and submit the email signup form */
async function fillSignupForm(page, { firstName, lastName, email, password }) {
  await expandEmailForm(page);

  if (firstName) {
    await page.locator('#user_first_name').fill(firstName);
  }
  if (lastName) {
    const lastNameField = page.locator('#user_last_name');
    if (await lastNameField.isVisible()) {
      await lastNameField.fill(lastName);
    }
  }
  await page.locator('#user_email').fill(email);
  await page.locator('#user_password').fill(password);

  const confirmField = page.locator('#user_password_confirmation');
  if (await confirmField.isVisible()) {
    await confirmField.fill(password);
  }

  // Click "Create Account" specifically (not the Google button)
  await page.getByRole('button', { name: 'Create Account' }).click();
  await page.waitForLoadState('networkidle');
}

// ─── Landing Page ───────────────────────────────────────────

test.describe('Landing Page', () => {
  test('loads with hero, pricing, and CTA', async ({ page }) => {
    await page.goto('/');
    await expect(page).toHaveTitle(/1mins/i);
    await expect(page.getByText('Standard').first()).toBeVisible();
    await expect(page.getByRole('link', { name: /get started|sign up|start/i }).first()).toBeVisible();
    await expect(page.getByRole('link', { name: 'Blog' }).first()).toBeVisible();
  });

  test('blog page shows posts', async ({ page }) => {
    await page.goto('/blog');
    await expect(page).toHaveTitle(/blog/i);
    // At least one post link
    const links = page.locator('a[href*="/blog/"]');
    expect(await links.count()).toBeGreaterThan(0);
  });
});

// ─── Signup Flow ─────────────────────────────────────────────

test.describe('Signup Flow', () => {
  test('email form expands and shows fields', async ({ page }) => {
    await page.goto('/users/sign_up');
    await expandEmailForm(page);

    await expect(page.locator('#user_email')).toBeVisible();
    await expect(page.locator('#user_password')).toBeVisible();
    await expect(page.locator('#user_first_name')).toBeVisible();
  });

  test('signup with valid details succeeds', async ({ page }) => {
    const email = `e2e-test-${Date.now()}@gmail.com`;
    await page.goto('/users/sign_up');

    await fillSignupForm(page, {
      firstName: 'E2E',
      email,
      password: 'TestPass123!',
    });

    const body = await page.textContent('body');
    const url = page.url();

    // Should show confirmation message or redirect to sign_in/dashboard
    const success =
      url.includes('/sign_in') ||
      url.includes('/dashboard') ||
      url.includes('/projects') ||
      body.toLowerCase().includes('confirmation') ||
      body.toLowerCase().includes('verify') ||
      body.toLowerCase().includes('welcome');
    expect(success).toBeTruthy();
  });

  test('signup without last name succeeds', async ({ page }) => {
    const email = `e2e-nolast-${Date.now()}@gmail.com`;
    await page.goto('/users/sign_up');

    await fillSignupForm(page, {
      firstName: 'NoLast',
      email,
      password: 'TestPass123!',
    });

    const body = await page.textContent('body');
    expect(body.toLowerCase()).not.toContain("last name can't be blank");
  });

  test('rejects disposable email', async ({ page }) => {
    await page.goto('/users/sign_up');

    await fillSignupForm(page, {
      firstName: 'Spam',
      email: 'spam@mailinator.com',
      password: 'TestPass123!',
    });

    // Error might be in collapsed section — expand it
    await expandEmailForm(page);
    const body = await page.textContent('body');
    const hasError = body.toLowerCase().includes('disposable') ||
                     body.toLowerCase().includes('error') ||
                     body.toLowerCase().includes('prohibited');
    expect(hasError).toBeTruthy();
  });

  test('rejects duplicate email', async ({ page }) => {
    const email = `e2e-dup-${Date.now()}@gmail.com`;

    // First signup
    await page.goto('/users/sign_up');
    await fillSignupForm(page, { firstName: 'First', email, password: 'TestPass123!' });

    // Second signup with same email
    await page.goto('/users/sign_up');
    await fillSignupForm(page, { firstName: 'Second', email, password: 'TestPass123!' });

    await expandEmailForm(page);
    const body = await page.textContent('body');
    const hasError = body.toLowerCase().includes('already been taken') ||
                     body.toLowerCase().includes('error') ||
                     body.toLowerCase().includes('prohibited');
    expect(hasError).toBeTruthy();
  });
});

// ─── Google OAuth ────────────────────────────────────────────

test.describe('Google OAuth', () => {
  test('button exists on signup page', async ({ page }) => {
    await page.goto('/users/sign_up');
    const googleBtn = page.getByRole('button', { name: /google/i });
    await expect(googleBtn).toBeVisible();
  });

  test('button exists on login page', async ({ page }) => {
    await page.goto('/users/sign_in');
    const googleBtn = page.getByRole('button', { name: /google/i }).or(
      page.getByRole('link', { name: /google/i })
    );
    await expect(googleBtn.first()).toBeVisible();
  });
});

// ─── Authenticated Flow ──────────────────────────────────────

test.describe('Authenticated Flow', () => {
  const loginEmail = process.env.TEST_LOGIN_EMAIL;
  const loginPassword = process.env.TEST_LOGIN_PASSWORD;

  test.skip(!loginEmail, 'Set TEST_LOGIN_EMAIL + TEST_LOGIN_PASSWORD');

  async function login(page) {
    await page.goto('/users/sign_in');

    // Expand email form if login page also has a toggle
    const toggle = page.getByText('sign in with email', { exact: false });
    if (await toggle.isVisible().catch(() => false)) {
      await toggle.click();
      await page.waitForTimeout(500);
    }

    await page.locator('#user_email').fill(loginEmail);
    await page.locator('#user_password').fill(loginPassword);
    await page.getByRole('button', { name: /sign in|log in/i }).click();
    await page.waitForLoadState('networkidle');
  }

  test('login and see dashboard', async ({ page }) => {
    await login(page);
    expect(page.url()).toMatch(/dashboard|projects/);
  });

  test('create project redirects to checkout', async ({ page }) => {
    await login(page);
    await page.goto('/projects/new');

    const nameInput = page.locator('#project_name, input[name*="name"]').first();
    await nameInput.fill(`e2e-test-${Date.now()}`);

    // Select plan if visible
    const standardRadio = page.locator('input[value="standard"]');
    if (await standardRadio.isVisible().catch(() => false)) {
      await standardRadio.click();
    }

    // Fill API key if present
    const apiKeyInput = page.locator('input[name*="api_key"], textarea[name*="api_key"]').first();
    if (await apiKeyInput.isVisible().catch(() => false)) {
      await apiKeyInput.fill('sk-test-fake-key-for-e2e');
    }

    // Fill bot token if present
    const botInput = page.locator('input[name*="telegram"], input[name*="bot_token"]').first();
    if (await botInput.isVisible().catch(() => false)) {
      await botInput.fill('123456789:ABCDefGHIjklMNOpqrSTUvwxYZ-test');
    }

    await page.getByRole('button', { name: /deploy|create|submit/i }).click();
    await page.waitForLoadState('networkidle');

    const url = page.url();
    const isCheckout = url.includes('creem.io') || url.includes('checkout');
    const isProject = url.includes('/projects/');
    expect(isCheckout || isProject).toBeTruthy();
  });
});

// ─── SEO & Meta ──────────────────────────────────────────────

test.describe('SEO & Meta', () => {
  test('homepage has OG and Twitter meta tags', async ({ page }) => {
    await page.goto('/');

    const ogTitle = await page.locator('meta[property="og:title"]').getAttribute('content');
    expect(ogTitle).toBeTruthy();

    const ogDesc = await page.locator('meta[property="og:description"]').getAttribute('content');
    expect(ogDesc).toBeTruthy();

    const twitterCard = await page.locator('meta[name="twitter:card"]').getAttribute('content');
    expect(twitterCard).toBeTruthy();

    const canonical = await page.locator('link[rel="canonical"]').getAttribute('href');
    expect(canonical).toContain('1mins.in');
  });

  test('blog post has JSON-LD Article schema', async ({ page }) => {
    await page.goto('/blog/openclaw-hosting-made-simple-no-devops-required');

    const jsonLd = await page.locator('script[type="application/ld+json"]').textContent();
    expect(jsonLd).toBeTruthy();

    const schema = JSON.parse(jsonLd);
    expect(schema['@type']).toBe('Article');
    expect(schema.author).toBeTruthy();
  });

  test('sitemap.xml accessible with URLs', async ({ page }) => {
    const res = await page.goto('/sitemap.xml');
    expect(res.status()).toBe(200);
    const body = await page.textContent('body');
    expect(body).toContain('1mins.in');
  });

  test('robots.txt accessible', async ({ page }) => {
    const res = await page.goto('/robots.txt');
    expect(res.status()).toBe(200);
  });

  test('IndexNow key accessible', async ({ page }) => {
    const res = await page.goto('/5a0fb0845cdae266a2a5154bb83b18ae.txt');
    expect(res.status()).toBe(200);
  });
});
