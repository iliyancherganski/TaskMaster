/**
 * Central security utilities for URL validation, CSS escaping, and file upload hardening.
 */

export const MAX_UPLOAD_FILE_SIZE_BYTES = 50 * 1024 * 1024; // 50 MB
export const MAX_INLINE_DATA_URL_BYTES = 5 * 1024 * 1024; // 5 MB fallback cap

const BLOCKED_EXTENSIONS = new Set([
  "html",
  "htm",
  "xhtml",
  "shtml",
  "svg",
  "svgz",
  "js",
  "mjs",
  "cjs",
  "exe",
  "dll",
  "bat",
  "cmd",
  "com",
  "msi",
  "scr",
  "vbs",
  "vbe",
  "wsf",
  "wsh",
  "ps1",
  "psm1",
  "sh",
  "bash",
  "php",
  "phtml",
  "jsp",
  "asp",
  "aspx",
  "swf",
  "hta",
]);

const BLOCKED_MIME_TYPES = new Set([
  "text/html",
  "application/xhtml+xml",
  "image/svg+xml",
  "text/javascript",
  "application/javascript",
  "application/x-javascript",
  "application/x-msdownload",
  "application/x-msdos-program",
  "application/x-executable",
  "application/x-sh",
  "application/x-httpd-php",
]);

const SAFE_RASTER_DATA_IMAGE_RE =
  /^data:image\/(?:png|jpe?g|gif|webp|bmp|avif|x-icon|vnd\.microsoft\.icon);base64,[a-z0-9+/=\s]+$/i;

const SAFE_IMG_TAG_DATA_RE =
  /^data:image\/(?:png|jpe?g|gif|webp|bmp|avif|x-icon|vnd\.microsoft\.icon|svg\+xml)[;,]/i;

/**
 * Strips ASCII control characters and leading/trailing whitespace used to bypass scheme checks.
 */
function cleanRawUrl(raw: string | null | undefined): string {
  if (!raw || typeof raw !== "string") return "";
  return raw.replace(/[\u0000-\u001F\u007F]+/g, "").trim();
}

/**
 * Validates a URL intended for clickable `<a href="...">` navigation.
 * Blocks `javascript:`, `vbscript:`, `data:text/html`, `data:image/svg+xml`, etc.
 */
export function getSafeHref(
  rawUrl: string | null | undefined,
  options: { allowBlob?: boolean; allowDataImage?: boolean } = {}
): string {
  const { allowBlob = true, allowDataImage = true } = options;
  const cleaned = cleanRawUrl(rawUrl);
  if (!cleaned) return "#";

  // Allow in-page anchor links and single-slash relative paths
  if (cleaned.startsWith("#")) return cleaned;
  if (cleaned.startsWith("/") && !cleaned.startsWith("//")) return cleaned;

  if (allowDataImage && SAFE_RASTER_DATA_IMAGE_RE.test(cleaned)) {
    return cleaned;
  }

  try {
    const parsed = new URL(cleaned);
    const protocol = parsed.protocol.toLowerCase();
    if (protocol === "https:" || protocol === "http:" || protocol === "mailto:") {
      return cleaned;
    }
    if (allowBlob && protocol === "blob:") {
      return cleaned;
    }
  } catch {
    return "#";
  }

  return "#";
}

/**
 * Validates a URL intended for `<img src>`, `<video src>`, or CSS background images.
 * Note: `<img>` renders SVG data URIs in a non-scripted isolated image context, preserving local SVG icons/avatars.
 */
export function getSafeMediaSrc(rawUrl: string | null | undefined): string {
  const cleaned = cleanRawUrl(rawUrl);
  if (!cleaned) return "";

  if (cleaned.startsWith("/") && !cleaned.startsWith("//")) return cleaned;
  if (SAFE_IMG_TAG_DATA_RE.test(cleaned)) return cleaned;

  try {
    const parsed = new URL(cleaned);
    const protocol = parsed.protocol.toLowerCase();
    if (protocol === "https:" || protocol === "http:" || protocol === "blob:") {
      return cleaned;
    }
  } catch {
    return "";
  }

  return "";
}

/**
 * Safely quotes and escapes a validated media URL for inline CSS `backgroundImage: url("...")`.
 */
export function getSafeCssBackgroundUrl(rawUrl: string | null | undefined): string {
  const safe = getSafeMediaSrc(rawUrl);
  if (!safe) return "none";
  const escaped = safe.replace(/["\\()\n\r]/g, (ch) => `\\${ch}`);
  return `url("${escaped}")`;
}

/**
 * Normalizes and validates user-entered external URLs in forms/modals.
 * Rejects dangerous protocols (`javascript:`, `vbscript:`, `data:`, `file:`).
 */
export function normalizeExternalUrl(
  rawInput: string | null | undefined,
  options: { allowBlob?: boolean; allowDataImage?: boolean; allowHash?: boolean } = {}
): { url: string | null; error?: string } {
  const cleaned = cleanRawUrl(rawInput);
  if (!cleaned) return { url: null };

  if (options.allowHash && cleaned.startsWith("#")) {
    return { url: cleaned };
  }

  if (options.allowDataImage && SAFE_RASTER_DATA_IMAGE_RE.test(cleaned)) {
    return { url: cleaned };
  }

  // Check if input already specifies a scheme (e.g. "javascript:...", "http://...", "mailto:...")
  const schemeMatch = cleaned.match(/^([a-zA-Z][a-zA-Z0-9+.-]*):/);
  let candidate = cleaned;

  if (schemeMatch) {
    const scheme = schemeMatch[1].toLowerCase();
    if (scheme === "http" || scheme === "https" || scheme === "mailto") {
      candidate = cleaned;
    } else if (scheme === "blob" && options.allowBlob) {
      candidate = cleaned;
    } else {
      return {
        url: null,
        error: `Unsupported or unsafe URL protocol "${scheme}:". Please use https:// or http://.`,
      };
    }
  } else {
    candidate = `https://${cleaned}`;
  }

  try {
    const parsed = new URL(candidate);
    const protocol = parsed.protocol.toLowerCase();
    if (
      protocol === "https:" ||
      protocol === "http:" ||
      protocol === "mailto:" ||
      (options.allowBlob && protocol === "blob:")
    ) {
      return { url: candidate };
    }
  } catch {
    return { url: null, error: "Invalid URL format. Please enter a valid web address." };
  }

  return { url: null, error: "Unsupported URL protocol." };
}

/**
 * Generates a cryptographically random UUID string for storage object paths.
 */
export function generateSecureId(): string {
  if (typeof crypto !== "undefined" && typeof crypto.randomUUID === "function") {
    return crypto.randomUUID();
  }
  if (typeof crypto !== "undefined" && typeof crypto.getRandomValues === "function") {
    const bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    const hex = Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
    return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
  }
  throw new Error("Secure random generator is unavailable in this environment.");
}

/**
 * Validates a File before uploading to Supabase Storage or encoding as a fallback Data URL.
 * Blocks active web/script/executable formats (e.g., .html, .svg, .js, .exe) and enforces size caps.
 */
export function validateUploadFile(file: File): { valid: boolean; error?: string } {
  if (!file) {
    return { valid: false, error: "No file provided." };
  }

  if (file.size > MAX_UPLOAD_FILE_SIZE_BYTES) {
    const maxMb = Math.round(MAX_UPLOAD_FILE_SIZE_BYTES / (1024 * 1024));
    return {
      valid: false,
      error: `File "${file.name}" exceeds the ${maxMb} MB maximum upload size.`,
    };
  }

  const nameParts = file.name.toLowerCase().split(".");
  const ext = nameParts.length > 1 ? nameParts[nameParts.length - 1].trim() : "";
  if (ext && BLOCKED_EXTENSIONS.has(ext)) {
    return {
      valid: false,
      error: `Uploading ".${ext}" files is blocked for security reasons. Please upload standard images (PNG, JPG, WebP), videos (MP4, WebM), PDFs, or documents.`,
    };
  }

  // Check double extensions for active web content (e.g., payload.html.svg)
  for (let i = 1; i < nameParts.length; i++) {
    const subExt = nameParts[i].trim();
    if (subExt === "html" || subExt === "htm" || subExt === "xhtml" || subExt === "svg") {
      return {
        valid: false,
        error: `Uploading active HTML/SVG files is blocked for security reasons.`,
      };
    }
  }

  const mime = (file.type || "").toLowerCase().split(";")[0].trim();
  if (mime && BLOCKED_MIME_TYPES.has(mime)) {
    return {
      valid: false,
      error: `File type "${mime}" is not permitted for security reasons.`,
    };
  }

  return { valid: true };
}

/**
 * Builds a traversal-safe, non-guessable storage object path with a sanitized alphanumeric extension.
 */
export function buildSafeStoragePath(folderPrefix: string, originalFileName: string): string {
  const safeFolder = folderPrefix
    .replace(/[^a-zA-Z0-9/_-]/g, "_")
    .replace(/\.+/g, "_")
    .replace(/^\/+|\/+$/g, "");

  const rawParts = originalFileName.split(".");
  const rawExt = rawParts.length > 1 ? rawParts.pop() || "" : "";
  const safeExt = rawExt.replace(/[^a-zA-Z0-9]/g, "").toLowerCase().slice(0, 10);

  const uniqueName = safeExt ? `${generateSecureId()}.${safeExt}` : generateSecureId();
  return safeFolder ? `${safeFolder}/${uniqueName}` : uniqueName;
}
