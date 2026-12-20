// A database file that drops a function and makes it again must give the
// right to call it back to whoever calls it: in this project a new function
// gets no rights by default (only postgres may run it). On 20 Dec 2026
// guide_days_tips.sql re-made guide_hold without the server's grant, so
// every guide booking would have failed with "permission denied".
const test = require("node:test");
const assert = require("node:assert");
const fs = require("node:fs");
const path = require("node:path");

const backendDir = path.join(__dirname, "..");
const repoDir = path.join(backendDir, "..");
const sqlDir = path.join(repoDir, "supabase");

// Names called with .rpc("name") in the given files.
function rpcNames(files) {
  const names = new Set();
  for (const file of files) {
    const text = fs.readFileSync(file, "utf8");
    for (const m of text.matchAll(/\.rpc\(\s*["'`]([a-z0-9_]+)["'`]/gi)) {
      names.add(m[1].toLowerCase());
    }
  }
  return names;
}

function serverFiles(dir = backendDir, out = []) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === "node_modules" || entry.name === "test") continue;
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) serverFiles(full, out);
    else if (entry.name.endsWith(".js")) out.push(full);
  }
  return out;
}

function portalFiles() {
  return ["admin/index.html", "partner/index.html"]
    .map((f) => path.join(repoDir, f))
    .filter((f) => fs.existsSync(f));
}

// Functions a file drops and then makes again.
function remade(sql) {
  const names = new Set();
  for (const m of sql.matchAll(/drop\s+function\s+(?:if\s+exists\s+)?public\.([a-z0-9_]+)\s*\(/gi)) {
    const name = m[1].toLowerCase();
    const made = new RegExp(`create\\s+(?:or\\s+replace\\s+)?function\\s+public\\.${name}\\s*\\(`, "i");
    if (made.test(sql.slice(m.index))) names.add(name);
  }
  return names;
}

function grants(sql, name, role) {
  const re = new RegExp(
    `grant\\s+execute\\s+on\\s+function\\s+public\\.${name}\\s*\\([^)]*\\)\\s+to\\s+([^;]+);`,
    "gi",
  );
  for (const m of sql.matchAll(re)) {
    if (m[1].split(",").map((r) => r.trim().toLowerCase()).includes(role)) return true;
  }
  return false;
}

const sqlFiles = fs.readdirSync(sqlDir).filter((f) => f.endsWith(".sql"));
const byServer = rpcNames(serverFiles());
const byPortals = rpcNames(portalFiles());

test("the server's functions keep their grant when a file makes them again", () => {
  assert.ok(byServer.has("guide_hold"), "expected the server to call guide_hold");
  const missing = [];
  for (const file of sqlFiles) {
    const sql = fs.readFileSync(path.join(sqlDir, file), "utf8");
    for (const name of remade(sql)) {
      if (byServer.has(name) && !grants(sql, name, "service_role")) {
        missing.push(`${file}: ${name} -> service_role`);
      }
    }
  }
  assert.deepStrictEqual(missing, []);
});

test("the portals' functions keep their grant when a file makes them again", () => {
  const missing = [];
  for (const file of sqlFiles) {
    const sql = fs.readFileSync(path.join(sqlDir, file), "utf8");
    for (const name of remade(sql)) {
      if (byPortals.has(name) && !grants(sql, name, "authenticated")) {
        missing.push(`${file}: ${name} -> authenticated`);
      }
    }
  }
  assert.deepStrictEqual(missing, []);
});

test("the check itself catches a file that forgets the grant", () => {
  const sql = `
    drop function if exists public.guide_hold(uuid);
    create or replace function public.guide_hold(p uuid) returns uuid language sql as $$ select p $$;
    revoke all on function public.guide_hold(uuid) from public, anon, authenticated;
  `;
  assert.ok(remade(sql).has("guide_hold"));
  assert.strictEqual(grants(sql, "guide_hold", "service_role"), false);
  const fixed = sql + "grant execute on function public.guide_hold(uuid) to service_role;";
  assert.strictEqual(grants(fixed, "guide_hold", "service_role"), true);
});
