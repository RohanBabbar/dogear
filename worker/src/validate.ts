// Pure input checks for POST /recap. No Cloudflare/Anthropic imports so it
// can be unit-tested with plain `node --test`.

export const MAX_BODY_BYTES = 32 * 1024; // 5 pages × 3000 chars + slack
export const MAX_SESSIONS = 5;
export const MAX_PAGE_TEXT = 3000; // the app trims OCR text to this too
export const MAX_NOTE = 280; // same limit as the app's note field
export const MAX_TITLE = 300;

export interface SessionIn {
  page: number;
  pageText: string;
  note: string | null;
}

export interface RecapRequest {
  deviceId: string;
  title: string;
  author: string;
  sessions: SessionIn[]; // oldest → newest
}

export type Validation =
  | { ok: true; value: RecapRequest }
  | { ok: false; status: number; error: string; message: string };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

function bad(message: string): Validation {
  return { ok: false, status: 400, error: "bad_request", message };
}

function str(v: unknown): string | null {
  return typeof v === "string" ? v : null;
}

export function validateRecapRequest(body: unknown): Validation {
  if (typeof body !== "object" || body === null) return bad("Body must be a JSON object.");
  const b = body as Record<string, unknown>;

  const deviceId = str(b.deviceId);
  if (!deviceId || !UUID.test(deviceId)) return bad("deviceId must be a UUID.");

  const title = str(b.title)?.trim();
  if (!title || title.length > MAX_TITLE) return bad("title is required (max 300 chars).");
  const author = (str(b.author) ?? "").trim().slice(0, MAX_TITLE);

  if (!Array.isArray(b.sessions) || b.sessions.length === 0) {
    return bad("sessions must be a non-empty array.");
  }
  if (b.sessions.length > MAX_SESSIONS) return bad(`At most ${MAX_SESSIONS} sessions.`);

  const sessions: SessionIn[] = [];
  for (const raw of b.sessions) {
    if (typeof raw !== "object" || raw === null) return bad("Each session must be an object.");
    const s = raw as Record<string, unknown>;
    const page = s.page;
    if (typeof page !== "number" || !Number.isInteger(page) || page < 0 || page > 99999) {
      return bad("session.page must be a whole number.");
    }
    const pageText = str(s.pageText) ?? "";
    const note = s.note == null ? null : str(s.note);
    if (pageText.length > MAX_PAGE_TEXT) return bad(`pageText max ${MAX_PAGE_TEXT} chars.`);
    if (note !== null && note.length > MAX_NOTE) return bad(`note max ${MAX_NOTE} chars.`);
    sessions.push({ page, pageText: pageText.trim(), note: note?.trim() || null });
  }

  // Need *some* of the reader's own text, or the model would have to invent.
  const ownText = sessions.map((s) => s.pageText + (s.note ?? "")).join("").trim();
  if (ownText.length < 40) {
    return {
      ok: false,
      status: 422,
      error: "not_enough_text",
      message: "Not enough text from your pages yet. Snap a page with readable text.",
    };
  }

  return { ok: true, value: { deviceId, title, author, sessions } };
}
