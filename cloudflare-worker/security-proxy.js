// Cloudflare Worker — capa de seguridad delante de Producción (<IP-PUBLICA-EJEMPLO>).
// No requiere dominio propio: se despliega en un subdominio gratis
// *.workers.dev. Cloudflare aplica protección DDoS/anti-bot de red a TODO
// el tráfico que pasa por su infraestructura de forma automática, sin
// configuración — lo que este script agrega encima es:
//   1. WAF ligero: bloquea patrones de SQLi/XSS en URL, query y body.
//   2. Rate limiting por IP (Workers KV), con límite más estricto en
//      /login para mitigar fuerza bruta.
//   3. Bloqueo de user-agents de herramientas de escaneo conocidas
//      (sqlmap, nikto, nmap, etc.).
//   4. Reverse proxy transparente hacia el origen real.
//
// Requiere un KV Namespace llamado RATE_LIMIT_KV enlazado en
// Settings → Variables → KV Namespace Bindings (ver README.md).

// IMPORTANTE: Workers no permite que fetch() apunte directo a una IP
// literal (Cloudflare lo bloquea como "Error 1003: Direct IP Access Not
// Allowed", abuso-prevención de su red). Por eso se usa el hostname
// público que AWS asigna automáticamente a la IP elástica de la EC2
// (resuelve exactamente a la misma IP, <IP-PUBLICA-EJEMPLO>) en vez de la IP
// cruda.
const ORIGIN = "http://<DNS-PUBLICO-EC2-EJEMPLO>";

const SQLI_XSS_PATTERNS = [
  /union(\s|\/\*.*\*\/)+select/i,
  /select\s+.+\s+from\s+/i,
  /insert\s+into/i,
  /drop\s+table/i,
  /<script/i,
  /javascript:/i,
  /onerror\s*=/i,
  /\.\.\/\.\.\//,
  /\bOR\b\s+['"]?1['"]?\s*=\s*['"]?1/i,
  /%3Cscript/i,
];

const SCANNER_UA_PATTERNS = [
  /sqlmap/i,
  /nikto/i,
  /nmap/i,
  /masscan/i,
  /acunetix/i,
  /nessus/i,
  /dirbuster/i,
  /gobuster/i,
  /wpscan/i,
];

// Los activos estáticos (CSS, JS, vendors, imágenes/fotos) no cuentan
// para el rate limit: una sola carga de página de menú pide 15-20 de
// estos archivos, así que contarlos agotaba la cuota en pocos clics y
// la página se iba quedando "sin CSS" (los últimos recursos pedidos
// llegaban a 429). El límite real debe aplicarse a rutas sensibles
// (login, formularios, acciones), no a servir archivos públicos.
const STATIC_ASSET_PATTERN = /^\/(css|js|vendors|img|imagenes|fonts)\//;

const RATE_LIMITS = {
  "/login": { max: 10, windowSeconds: 60 },
  default: { max: 180, windowSeconds: 60 },
};

export default {
  async fetch(request, env, ctx) {
    // Cualquier excepción no capturada acá se muestra al visitante como un
    // error genérico de Cloudflare (1101), sin pista de qué pasó. Se envuelve
    // todo el handler para que, pase lo que pase, siempre vuelva una
    // respuesta HTTP normal en vez de romper la petición.
    try {
      const url = new URL(request.url);
      const clientIp = request.headers.get("CF-Connecting-IP") || "0.0.0.0";

      if (await matchesWaf(request, url)) {
        return new Response("Bloqueado por el WAF: patrón sospechoso detectado.", {
          status: 403,
        });
      }

      const userAgent = request.headers.get("User-Agent") || "";
      if (SCANNER_UA_PATTERNS.some((p) => p.test(userAgent))) {
        return new Response("Acceso bloqueado.", { status: 403 });
      }

      if (await isRateLimited(env, clientIp, url.pathname)) {
        return new Response("Demasiadas peticiones. Intenta de nuevo en unos segundos.", {
          status: 429,
          headers: { "Retry-After": "60" },
        });
      }

      return await proxyToOrigin(request, url);
    } catch (err) {
      console.error("security-proxy: excepción no controlada", err);
      return new Response("Error temporal del proxy. Probá de nuevo en unos segundos.", {
        status: 502,
      });
    }
  },
};

async function matchesWaf(request, url) {
  const target = decodeURIComponent(url.pathname + "?" + url.search);
  if (SQLI_XSS_PATTERNS.some((p) => p.test(target))) return true;

  if (["POST", "PUT", "PATCH"].includes(request.method)) {
    const contentType = request.headers.get("content-type") || "";
    if (
      contentType.includes("application/x-www-form-urlencoded") ||
      contentType.includes("text/plain") ||
      contentType.includes("application/json")
    ) {
      const body = await request.clone().text();
      if (SQLI_XSS_PATTERNS.some((p) => p.test(body))) return true;
    }
  }
  return false;
}

async function isRateLimited(env, ip, pathname) {
  if (STATIC_ASSET_PATTERN.test(pathname)) return false;

  const rule = RATE_LIMITS[pathname] || RATE_LIMITS.default;
  const bucket = RATE_LIMITS[pathname] ? pathname : "general";
  const key = `rl:${bucket}:${ip}`;

  // Si Workers KV falla (cuota diaria agotada, error transitorio de
  // Cloudflare, etc.) se "falla abierto": se deja pasar la petición sin
  // contar el rate limit, en vez de dejar que la excepción suba y tire
  // abajo TODO el sitio con un 502 genérico. Perder el rate limiting por
  // un rato es mucho menos grave que un corte total del servicio — y
  // sigue quedando la protección DDoS/anti-bot automática de la red de
  // Cloudflare, que no depende de KV.
  try {
    const current = await env.RATE_LIMIT_KV.get(key);
    const count = current ? parseInt(current, 10) : 0;

    if (count >= rule.max) return true;

    await env.RATE_LIMIT_KV.put(key, String(count + 1), {
      expirationTtl: rule.windowSeconds,
    });
    return false;
  } catch (err) {
    console.error("security-proxy: KV no disponible, se deja pasar sin rate limit:", err);
    return false;
  }
}

async function proxyToOrigin(request, url) {
  const targetUrl = ORIGIN + url.pathname + (url.search || "");

  const forwardHeaders = new Headers(request.headers);
  forwardHeaders.delete("host");
  forwardHeaders.set("X-Forwarded-For", request.headers.get("CF-Connecting-IP") || "");
  forwardHeaders.set("X-Forwarded-Proto", "https");

  const init = {
    method: request.method,
    headers: forwardHeaders,
    redirect: "manual",
  };
  if (!["GET", "HEAD"].includes(request.method)) {
    init.body = request.body;
  }

  const originResponse = await fetch(targetUrl, init);

  // Con redirect:"manual", si el status no es un 3xx válido para construir
  // una Response (ej. viene como 0/opaco), se arma el redirect a mano a
  // partir del header Location en vez de reintentar copiar status/headers
  // tal cual (eso es lo que tira la excepción que termina en error 1101).
  const location = originResponse.headers.get("location");
  if (location && (originResponse.status < 200 || originResponse.status > 599)) {
    return Response.redirect(new URL(location, targetUrl).toString(), 302);
  }

  const responseHeaders = new Headers(originResponse.headers);
  responseHeaders.delete("content-encoding");
  responseHeaders.delete("content-length");

  return new Response(originResponse.body, {
    status: originResponse.status,
    statusText: originResponse.statusText,
    headers: responseHeaders,
  });
}
