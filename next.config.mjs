/** @type {import('next').NextConfig} */
const isDev = process.env.NODE_ENV !== "production";

// Dynamically permit custom or local Supabase origins configured in NEXT_PUBLIC_SUPABASE_URL
const extraConnectOrigins = [];
const extraRemotePatterns = [];
const rawSupabaseUrl = process.env.NEXT_PUBLIC_SUPABASE_URL;
if (rawSupabaseUrl) {
  try {
    const parsed = new URL(rawSupabaseUrl.trim());
    extraConnectOrigins.push(parsed.origin);
    const wsProtocol = parsed.protocol === "https:" ? "wss:" : "ws:";
    extraConnectOrigins.push(`${wsProtocol}//${parsed.host}`);
    if (
      !parsed.hostname.endsWith(".supabase.co") &&
      !parsed.hostname.endsWith(".supabase.in") &&
      parsed.hostname !== "your-project-id.supabase.co"
    ) {
      extraRemotePatterns.push({
        protocol: parsed.protocol.replace(":", ""),
        hostname: parsed.hostname,
      });
    }
  } catch {
    // Ignore malformed placeholder env URLs
  }
}

const cspDirectives = [
  "default-src 'self'",
  `script-src 'self' 'unsafe-inline'${isDev ? " 'unsafe-eval'" : ""}`,
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https:",
  "media-src 'self' data: blob: https:",
  "font-src 'self' data:",
  [
    "connect-src 'self'",
    "https://*.supabase.co",
    "wss://*.supabase.co",
    "https://*.supabase.in",
    "wss://*.supabase.in",
    ...extraConnectOrigins,
    ...(isDev ? ["ws:", "http:"] : []),
  ].join(" "),
  "frame-src 'self' https://www.youtube-nocookie.com https://www.youtube.com https://player.vimeo.com",
  "frame-ancestors 'none'",
  "object-src 'none'",
  "base-uri 'self'",
  "form-action 'self'",
].join("; ");

const nextConfig = {
  reactStrictMode: true,
  poweredByHeader: false,
  images: {
    remotePatterns: [
      { protocol: "https", hostname: "*.supabase.co" },
      { protocol: "https", hostname: "*.supabase.in" },
      { protocol: "https", hostname: "img.youtube.com" },
      { protocol: "https", hostname: "i.ytimg.com" },
      { protocol: "https", hostname: "i.vimeocdn.com" },
      { protocol: "https", hostname: "cdn.jsdelivr.net" },
      { protocol: "https", hostname: "avatars.githubusercontent.com" },
      { protocol: "https", hostname: "lh3.googleusercontent.com" },
      ...extraRemotePatterns,
    ],
  },
  async headers() {
    return [
      {
        source: "/:path*",
        headers: [
          { key: "X-Content-Type-Options", value: "nosniff" },
          { key: "X-Frame-Options", value: "DENY" },
          { key: "Referrer-Policy", value: "strict-origin-when-cross-origin" },
          {
            key: "Permissions-Policy",
            value: "camera=(), microphone=(), geolocation=(), browsing-topics=()",
          },
          { key: "X-DNS-Prefetch-Control", value: "on" },
          { key: "Content-Security-Policy", value: cspDirectives },
        ],
      },
    ];
  },
};

export default nextConfig;
