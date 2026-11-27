// Spirex 2.0 hybrid AI gateway.
// Required secrets: AI_API_KEY for OpenAI or DEEPSEEK_API_KEY for DeepSeek. Optional: AI_BASE_URL, AI_MODEL,
// AI_REVIEWER_API_KEY, AI_REVIEWER_BASE_URL, AI_REVIEWER_MODEL.
// Supabase verifies the caller JWT at the Edge Function gateway.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (status: number, body: unknown) => new Response(JSON.stringify(body), {
  status, headers: { ...cors, "Content-Type": "application/json" },
});

type ChatMessage = { role: "system" | "user" | "assistant"; content: unknown };

async function callModel(baseUrl: string, key: string, model: string,
  messages: ChatMessage[], timeoutMs = 45000): Promise<string> {
  const endpoint = `${baseUrl.replace(/\/$/, "")}/chat/completions`;
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const response = await fetch(endpoint, {
      method: "POST", signal: controller.signal,
      headers: { "Authorization": `Bearer ${key}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        model, messages,
        ...(model.includes("reasoner") ? {} : { temperature: 0.15 }),
      }),
    });
    const body = await response.text();
    if (!response.ok) throw new Error(`MODEL_HTTP_${response.status}: ${body.slice(0, 800)}`);
    const parsed = JSON.parse(body);
    const content = parsed?.choices?.[0]?.message?.content;
    if (typeof content === "string" && content.trim()) return content;
    if (Array.isArray(content)) {
      const text = content.map((part: any) => part?.text ?? "").join("\n").trim();
      if (text) return text;
    }
    throw new Error("MODEL_EMPTY_RESPONSE");
  } finally { clearTimeout(timeout); }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json(405, { error: "METHOD_NOT_ALLOWED" });
  try {
    const raw = await req.text();
    if (raw.length > 8_000_000) return json(413, { error: "REQUEST_TOO_LARGE" });
    const payload = JSON.parse(raw);
    const messages = payload?.messages;
    if (!Array.isArray(messages) || messages.length < 1 || messages.length > 8) {
      return json(400, { error: "INVALID_MESSAGES" });
    }
    const safeMessages: ChatMessage[] = messages.map((m: any) => {
      if (!m || !["system", "user", "assistant"].includes(m.role) || m.content == null)
        throw new Error("INVALID_MESSAGE_SHAPE");
      return { role: m.role, content: m.content };
    });
    const model = String(payload.model ?? Deno.env.get("AI_MODEL") ?? "gpt-4o-mini");
    const allowedModels = new Set(["gpt-4o", "gpt-4o-mini", "deepseek-chat", "deepseek-reasoner"]);
    if (!allowedModels.has(model)) return json(400, { error: "MODEL_NOT_ALLOWED" });
    let provider = "openai";
    let baseUrl = Deno.env.get("AI_BASE_URL") ?? "https://api.openai.com/v1";
    let primaryKey = Deno.env.get("AI_API_KEY") ?? "";
    if (model.startsWith("deepseek-")) {
      provider = "deepseek";
      baseUrl = Deno.env.get("DEEPSEEK_BASE_URL") ?? "https://api.deepseek.com/v1";
      primaryKey = Deno.env.get("DEEPSEEK_API_KEY") ?? "";
    }
    if (!primaryKey) return json(503, { error: `${provider.toUpperCase()}_NOT_CONFIGURED` });
    const primary = await callModel(baseUrl, primaryKey, model, safeMessages);

    // Optional independent critic. It reviews factual consistency and missing
    // fields, then asks the primary model to revise once. No reviewer means the
    // deterministic app-side TradeValidator remains the final gate.
    const reviewerKey = Deno.env.get("AI_REVIEWER_API_KEY");
    let reply = primary;
    let reviewed = false;
    if (reviewerKey) {
      const reviewerBase = Deno.env.get("AI_REVIEWER_BASE_URL") ?? baseUrl;
      const reviewerModel = Deno.env.get("AI_REVIEWER_MODEL") ?? model;
      const critique = await callModel(reviewerBase, reviewerKey, reviewerModel, [
        { role: "system", content: "راجع التحليل المالي المقدم بحثًا عن تناقضات رقمية أو ادعاءات غير مدعومة بالبيانات. لا تخترع أسعارًا أو مؤشرات. أعد قائمة موجزة بالمشكلات فقط، أو اكتب NO_ISSUES." },
        { role: "user", content: JSON.stringify({ marketInput: safeMessages, proposedAnalysis: primary }) },
      ], 25000);
      if (!critique.includes("NO_ISSUES")) {
        reply = await callModel(baseUrl, primaryKey, model, [
          ...safeMessages,
          { role: "assistant", content: primary },
          { role: "user", content: `راجع إجابتك السابقة وصحح فقط الأخطاء التالية دون اختراع بيانات. إذا لم تكن البيانات كافية فأصدر WAIT.\n${critique}` },
        ]);
      }
      reviewed = true;
    }
    return json(200, { reply, model, reviewed, provider, endpoint: new URL(baseUrl).host });
  } catch (error) {
    const message = error instanceof Error ? error.message : "UNKNOWN_ERROR";
    const status = message.includes("MODEL_HTTP_429") ? 429 :
      message.includes("MODEL_HTTP_5") ? 502 :
      message.includes("AbortError") ? 504 : 500;
    return json(status, { error: "AI_REQUEST_FAILED", detail: message.slice(0, 1000) });
  }
});
