import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import test from 'node:test';

const backendRoot = path.resolve(import.meta.dirname, '..');

test('wrangler.toml does not configure R2 or central media storage buckets', () => {
  const wrangler = fs.readFileSync(path.join(backendRoot, 'wrangler.toml'), 'utf8');
  assert.doesNotMatch(wrangler, /^\s*\[\[r2_buckets\]\]/m);
});

test('backend source contains no hardcoded secrets or stack-trace leaks', () => {
  const srcDir = path.join(backendRoot, 'src');
  const files = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith('.ts')) files.push(full);
    }
  };
  walk(srcDir);
  assert.ok(files.length >= 6);

  for (const file of files) {
    const content = fs.readFileSync(file, 'utf8');
    assert.doesNotMatch(content, /stack\s*:\s*err/i, `Possible stack leak in ${file}`);
    assert.doesNotMatch(content, /sk_live_|AKIA[0-9A-Z]{16}/, `Possible secret in ${file}`);
  }
});
