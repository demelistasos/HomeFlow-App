// node --test supabase/functions/login/handler_test.ts
import assert from "node:assert/strict";
import { test } from "node:test";
import { login } from "./handler.ts";

function world({ email = "niki@example.com" as string | null, allowed = true, status = 0 } = {}) {
  const log: unknown[] = [];
  const supabaseAdmin = {
    rpc: (fn: string, args: { name: string }) => {
      log.push([fn, args.name]);
      return { single: async () => ({ data: { allowed, email }, error: null }) };
    },
  };
  const supabase = {
    auth: {
      signInWithPassword: async (c: { email: string; password: string }) => {
        log.push(["signIn", c.email]);
        if (status) return { data: { session: null }, error: { status } };
        return c.password === "right" && c.email === email
          ? { data: { session: { access_token: "a", refresh_token: "r", user: { email } } }, error: null }
          : { data: { session: null }, error: { status: 400 } };
      },
    },
  };
  const call = async (body: unknown) => {
    const req = new Request("http://x", { method: "POST", body: JSON.stringify(body) });
    const res = await login(req, { supabase, supabaseAdmin });
    return { status: res.status, body: await res.json() };
  };
  return { call, log };
}

test("σωστός κωδικός: μόνο η σύνδεση, ποτέ το email", async () => {
  const w = world();
  assert.deepEqual(await w.call({ username: " Niki ", password: "right" }), {
    status: 200,
    body: { access_token: "a", refresh_token: "r" },
  });
  assert.deepEqual(w.log, [["login_try", "niki"], ["signIn", "niki@example.com"], ["login_ok", "niki"]]);
});

test("ίδια απάντηση για λάθος κωδικό, άγνωστο και άκυρο username", async () => {
  const wrong = { status: 401, body: { error: "wrong" } };
  assert.deepEqual(await world().call({ username: "niki", password: "x" }), wrong);
  const unknown = world({ email: null });
  assert.deepEqual(await unknown.call({ username: "nobody", password: "right" }), wrong);
  assert.equal(unknown.log.length, 2); // δοκίμασε κι εκεί κωδικό
  assert.deepEqual(await world().call({ username: "a' or 1=1", password: "right" }), wrong);
});

test("πάνω από το όριο δεν δοκιμάζεται κωδικός", async () => {
  const w = world({ allowed: false });
  assert.equal((await w.call({ username: "niki", password: "right" })).status, 429);
  assert.deepEqual(w.log, [["login_try", "niki"]]);
  assert.equal((await world({ status: 429 }).call({ username: "niki", password: "right" })).status, 429);
});

test("πρόβλημα διακομιστή δεν λέγεται λάθος κωδικός", async () => {
  assert.equal((await world({ status: 500 }).call({ username: "niki", password: "right" })).status, 500);
  assert.equal((await world().call({ username: "niki" })).status, 400);
});
