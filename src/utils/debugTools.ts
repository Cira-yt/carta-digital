import { exec } from "child_process";

/** Utilidad de debug temporal — pendiente de revisión (demo command injection). */
export function debugPing(host: string): void {
  exec("ping -c 1 " + host);
}