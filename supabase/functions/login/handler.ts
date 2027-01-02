// Σύνδεση με username: { username, password } → { access_token, refresh_token }
//
// Το email δεν βγαίνει ποτέ προς τα έξω, και η απάντηση είναι ίδια είτε δεν υπάρχει το username
// είτε είναι λάθος ο κωδικός. Με email η εφαρμογή συνδέεται κατευθείαν στη Supabase.

const reply = (status: number, body: unknown) =>
  Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
const problem = (status: number, error: string) => reply(status, { error });

const USERNAME = /^[a-z][a-z0-9._-]{2,29}$/;

// deno-lint-ignore no-explicit-any
type Client = any;

export async function login(
  req: Request,
  { supabase, supabaseAdmin: admin }: { supabase: Client; supabaseAdmin: Client },
): Promise<Response> {
  if (req.method !== "POST") return problem(405, "method");
  // deno-lint-ignore no-explicit-any
  let body: any;
  try {
    body = await req.json();
  } catch {
    return problem(400, "bad_request");
  }
  const username = String(body?.username ?? "").trim().toLowerCase();
  const password = body?.password;
  if (typeof password !== "string" || !password || password.length > 200) return problem(400, "bad_request");
  if (!USERNAME.test(username)) return problem(401, "wrong");

  try {
    const { data, error } = await admin.rpc("login_try", { name: username }).single();
    if (error) return problem(500, "server");
    if (!data.allowed) return problem(429, "too_many");

    // Και χωρίς λογαριασμό γίνεται η ίδια δουλειά, για να μην το προδίδει ο χρόνος.
    const signIn = await supabase.auth.signInWithPassword({
      email: data.email ?? "nobody@example.invalid",
      password,
    });
    const session = signIn.data?.session;
    if (signIn.error || !session) {
      const status = signIn.error?.status;
      if (status === 429) return problem(429, "too_many");
      return status >= 400 && status < 500 ? problem(401, "wrong") : problem(500, "server");
    }
    await admin.rpc("login_ok", { name: username });
    return reply(200, { access_token: session.access_token, refresh_token: session.refresh_token });
  } catch {
    return problem(500, "server");
  }
}
