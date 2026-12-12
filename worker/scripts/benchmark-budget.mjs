// Local evaluation safety ledger. Contains usage metadata only, never keys or household input.
import { DatabaseSync } from 'node:sqlite';
import { createHash } from 'node:crypto';
import { mkdirSync } from 'node:fs';
import { dirname, isAbsolute } from 'node:path';

export function verifyPricing(p) {
  if (!p || typeof p.source !== 'string' || !p.source || !/^\d{4}-\d{2}-\d{2}$/.test(p.asOf || '') ||
      !['inputPerMillion', 'cachedInputPerMillion', 'outputPerMillion'].every(k => Number.isFinite(p[k]) && p[k] >= 0) ||
      p.cachedInputPerMillion > p.inputPerMillion || p.inputPerMillion + p.outputPerMillion === 0) {
    throw Error('PRICING_NOT_CONFIGURED');
  }
  return p;
}

export function costEstimate(provider, usage, price) {
  if (!usage || !Number.isSafeInteger(usage.input) || !Number.isSafeInteger(usage.output) || usage.input < 0 || usage.output < 0) return null;
  const cached = usage.cached ?? 0, reasoning = usage.reasoning ?? 0;
  if (![cached, reasoning].every(n => Number.isSafeInteger(n) && n >= 0) || cached > usage.input) return null;
  return ((usage.input - cached) * price.inputPerMillion + cached * price.cachedInputPerMillion +
    (usage.output + (provider === 'gemini' ? reasoning : 0)) * price.outputPerMillion) / 1e6;
}

export class BenchmarkBudget {
  constructor(file, maxUSD, pricing) {
    if (!isAbsolute(file) || !(maxUSD > 0 && maxUSD <= 10)) throw Error('FIRST_ROUND_BUDGET_REQUIRES_ABSOLUTE_LEDGER_AND_MAX_10_USD');
    for (const p of Object.values(pricing)) verifyPricing(p);
    const signature = createHash('sha256').update(JSON.stringify(Object.entries(pricing).sort())).digest('hex');
    this.cap = Math.floor(maxUSD * 1e6);
    mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
    this.db = new DatabaseSync(file);
    this.db.exec('PRAGMA busy_timeout=5000; CREATE TABLE IF NOT EXISTS budget(id INTEGER PRIMARY KEY CHECK(id=1), cap INTEGER NOT NULL, pricing TEXT NOT NULL); CREATE TABLE IF NOT EXISTS calls(id TEXT PRIMARY KEY, provider TEXT NOT NULL, model TEXT NOT NULL, reserved INTEGER NOT NULL, status TEXT NOT NULL, cost REAL, usage TEXT);');
    this.db.prepare('INSERT OR IGNORE INTO budget VALUES(1,?,?)').run(this.cap, signature);
    const saved = this.db.prepare('SELECT * FROM budget WHERE id=1').get();
    if (saved.cap !== this.cap || saved.pricing !== signature) { this.close(); throw Error('BUDGET_CONFIGURATION_CHANGED'); }
  }
  reserve(id, provider, model, ceilingUSD) {
    const amount = Math.ceil(ceilingUSD * 1e6);
    if (!Number.isSafeInteger(amount) || amount <= 0) throw Error('INVALID_RESERVATION');
    this.db.exec('BEGIN IMMEDIATE');
    try {
      if (this.db.prepare('SELECT id FROM calls WHERE id=?').get(id)) throw Error('REQUEST_ALREADY_RESERVED');
      const used = this.db.prepare('SELECT COALESCE(SUM(reserved),0) AS n FROM calls').get().n;
      if (used + amount > this.cap) throw Error('BUDGET_EXHAUSTED');
      this.db.prepare('INSERT INTO calls(id,provider,model,reserved,status) VALUES(?,?,?,?,?)').run(id, provider, model, amount, 'started');
      this.db.exec('COMMIT');
    } catch (e) { this.db.exec('ROLLBACK'); throw e; }
  }
  finish(id, status, usage, cost) {
    this.db.prepare('UPDATE calls SET status=?,usage=?,cost=? WHERE id=?').run(status, usage ? JSON.stringify(usage) : null, cost, id);
    // Never refund reservations, even after success or an ambiguous network failure.
  }
  snapshot() {
    const r = this.db.prepare('SELECT COUNT(*) AS calls,COALESCE(SUM(reserved),0) AS reserved FROM calls').get();
    return { maxUSD: this.cap / 1e6, reservedCeilingUSD: r.reserved / 1e6, reservedRequests: r.calls };
  }
  close() { this.db.close(); }
}
