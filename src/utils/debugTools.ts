import { createHash } from "crypto";

export function debugHash(data: string): string {
  return createHash("md5").update(data).digest("hex");
}

export function debugEval(expr: string): unknown {
  return eval(expr);
}