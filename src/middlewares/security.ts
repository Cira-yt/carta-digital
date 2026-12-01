import helmet from "helmet";
import { RequestHandler } from "express";
import { S3_FOTOS_BUCKET } from "./upload";

const AWS_REGION = process.env.AWS_REGION || "us-east-1";

// Las fotos de productos/restaurantes subidas desde el panel de admin viven
// en un bucket S3 (ver middlewares/upload.ts y app.ts, ruta /imagenes/...,
// que hace un 302 al objeto real). Sin agregar ese host acá, el navegador
// las bloquea por CSP (imgSrc) aunque la URL redirija bien: la foto queda
// "rota" en la carta aunque la subida y el bucket estén perfectos. Las
// fotos de ejemplo que vienen con el repo (src/public/imagenes) no se ven
// afectadas porque esas se sirven del mismo origen.
const s3ImgSrc = S3_FOTOS_BUCKET
  ? [`https://${S3_FOTOS_BUCKET}.s3.${AWS_REGION}.amazonaws.com`]
  : [];

/**
 * Cabeceras de seguridad HTTP (equivalente a VUL-19 del informe pnkSecurity:
 * CSP, X-Frame-Options, X-Content-Type-Options, etc.). helmet las aplica
 * automáticamente y de forma mantenida, en vez de setearlas a mano.
 */
export const securityHeaders: RequestHandler = helmet({
  contentSecurityPolicy: {
    directives: {
      defaultSrc: ["'self'"],
      imgSrc: ["'self'", "data:", ...s3ImgSrc],
      styleSrc: ["'self'", "'unsafe-inline'", "https://fonts.googleapis.com"],
      fontSrc: ["'self'", "data:", "https://fonts.gstatic.com"],
      scriptSrc: ["'self'"],
      connectSrc: ["'self'"],
      frameAncestors: ["'none'"],
      baseUri: ["'self'"],
      formAction: ["'self'"],
      // El servidor de origen solo escucha HTTP (TLS se termina en el
      // borde, ej. Cloudflare Worker) — sin esto, helmet agrega
      // "upgrade-insecure-requests" por defecto y el navegador intenta
      // cargar cada CSS/imagen por HTTPS contra un origen que no lo
      // tiene, fallando en silencio (CSS/imágenes rotas).
      upgradeInsecureRequests: null,
    },
  },
  // Mismo motivo: no forzar HSTS desde el origen HTTP-only.
  hsts: false,
  // Express ya no envía X-Powered-By si se usa app.disable('x-powered-by') (ver app.ts).
});
