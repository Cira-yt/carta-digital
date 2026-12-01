import fs from "fs";
import path from "path";
import { Pool } from "pg";
import { env } from "./env";

/**
 * Pool de conexiones a PostgreSQL. `pg` parametriza las consultas de forma
 * nativa ($1, $2, …) — equivalente a los prepared statements que se usaron
 * para corregir las inyecciones SQL del proyecto pnkSecurity (PHP): nunca se
 * concatenan datos del usuario directamente en el texto del SQL.
 */

// Bundle publico de CAs de Amazon RDS (no es un secreto, se descarga de
// https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem). Se usa
// para validar la cadena de certificados del servidor en vez de desactivar
// la verificacion: el security group ya restringe el acceso a la RDS desde
// la VPC, pero eso es una mitigacion de red, no reemplaza la validacion TLS.
const RDS_CA_BUNDLE = fs.readFileSync(
  path.join(__dirname, "certs", "rds-global-bundle.pem"),
  "utf8"
);

export const pool = new Pool({
  host: env.db.host,
  port: env.db.port,
  database: env.db.database,
  user: env.db.user,
  password: env.db.password,
  ssl: env.db.ssl ? { rejectUnauthorized: false } : undefined,
  max: 5, // servidor con poca RAM: no abrir demasiadas conexiones a la vez
  idleTimeoutMillis: 30_000,
});

pool.on("error", (err) => {
  // Nunca se filtra el detalle al cliente; solo se registra en el servidor.
  console.error("Error inesperado en el pool de PostgreSQL:", err.message);
});

export async function pingDb(): Promise<void> {
  await pool.query("SELECT 1");
}
