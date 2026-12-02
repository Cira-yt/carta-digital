import { Pool } from "pg";
import { env } from "./env";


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
  console.error("Error inesperado en el pool de PostgreSQL:", err.message);
});

export async function pingDb(): Promise<void> {
  await pool.query("SELECT 1");
}