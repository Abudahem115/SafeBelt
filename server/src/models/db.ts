import initSqlJs, { Database } from 'sql.js';
import fs from 'fs';
import path from 'path';
import { config } from '../config';

export interface EmergencyRecord {
  id?: number;
  device_id: string;
  event_id: string;
  event_type: string;
  battery_percentage: number;
  received_at: string;
  location_available: number;
  latitude: number | null;
  longitude: number | null;
  accuracy_meters: number | null;
  location_source: string | null;
  state: string; // RECEIVED | LINE_PENDING | LINE_SENT | FAILED
  created_at?: string;
  updated_at?: string;
}

export interface WebhookRecord {
  id?: number;
  source_type: string;
  user_id: string | null;
  group_id: string | null;
  raw_payload: string | null;
  received_at: string;
}

class SqliteDatabase {
  private db: Database | null = null;
  private filePath: string;
  private initPromise: Promise<void>;

  constructor() {
    const rawPath = config.databasePath || './data/safebelt.db';
    this.filePath = path.isAbsolute(rawPath)
      ? rawPath
      : path.join(__dirname, '..', '..', rawPath);

    this.initPromise = this.init();
  }

  private async init(): Promise<void> {
    const SQL = await initSqlJs();

    const dir = path.dirname(this.filePath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }

    if (fs.existsSync(this.filePath)) {
      try {
        const fileBuffer = fs.readFileSync(this.filePath);
        this.db = new SQL.Database(fileBuffer);
      } catch (err) {
        console.error(`[SQLite] Failed to load existing db file at ${this.filePath}, creating new:`, err);
        this.db = new SQL.Database();
      }
    } else {
      this.db = new SQL.Database();
    }

    this.createTables();
    this.persistToDisk();
  }

  public async ensureReady(): Promise<void> {
    await this.initPromise;
  }

  private createTables(): void {
    if (!this.db) return;

    this.db.run(`
      CREATE TABLE IF NOT EXISTS emergency_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        device_id TEXT NOT NULL,
        event_id TEXT NOT NULL,
        event_type TEXT NOT NULL,
        battery_percentage INTEGER NOT NULL,
        received_at TEXT NOT NULL,
        location_available INTEGER NOT NULL,
        latitude REAL,
        longitude REAL,
        accuracy_meters REAL,
        location_source TEXT,
        state TEXT NOT NULL DEFAULT 'RECEIVED',
        created_at TEXT NOT NULL DEFAULT (datetime('now')),
        updated_at TEXT NOT NULL DEFAULT (datetime('now')),
        UNIQUE(device_id, event_id)
      );

      CREATE TABLE IF NOT EXISTS line_webhooks (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source_type TEXT,
        user_id TEXT,
        group_id TEXT,
        raw_payload TEXT,
        received_at TEXT NOT NULL DEFAULT (datetime('now'))
      );
    `);
  }

  public persistToDisk(): void {
    if (!this.db) return;
    try {
      const data = this.db.export();
      const buffer = Buffer.from(data);
      const tmpPath = `${this.filePath}.tmp`;
      fs.writeFileSync(tmpPath, buffer);
      fs.renameSync(tmpPath, this.filePath);
    } catch (err) {
      console.error(`[SQLite] Error persisting SQLite database to ${this.filePath}:`, err);
    }
  }

  public clear(): void {
    if (!this.db) return;
    this.db.run('DELETE FROM emergency_events');
    this.db.run('DELETE FROM line_webhooks');
    this.persistToDisk();
  }

  public findEmergencyEvent(deviceId: string, eventId: string): EmergencyRecord | undefined {
    if (!this.db) return undefined;
    const stmt = this.db.prepare(
      'SELECT id, device_id, event_id, event_type, battery_percentage, received_at, location_available, latitude, longitude, accuracy_meters, location_source, state, created_at, updated_at FROM emergency_events WHERE device_id = :deviceId AND event_id = :eventId'
    );
    stmt.bind({ ':deviceId': deviceId, ':eventId': eventId });

    if (stmt.step()) {
      const row = stmt.getAsObject() as any;
      stmt.free();
      return {
        id: row.id,
        device_id: row.device_id,
        event_id: row.event_id,
        event_type: row.event_type,
        battery_percentage: row.battery_percentage,
        received_at: row.received_at,
        location_available: row.location_available,
        latitude: row.latitude ?? null,
        longitude: row.longitude ?? null,
        accuracy_meters: row.accuracy_meters ?? null,
        location_source: row.location_source ?? null,
        state: row.state,
        created_at: row.created_at,
        updated_at: row.updated_at,
      };
    }
    stmt.free();
    return undefined;
  }

  public saveEmergencyEvent(record: Omit<EmergencyRecord, 'id' | 'created_at' | 'updated_at'>): EmergencyRecord {
    if (!this.db) throw new Error('Database not initialized');

    const existing = this.findEmergencyEvent(record.device_id, record.event_id);
    if (existing) return existing;

    const now = new Date().toISOString();
    this.db.run(
      `INSERT INTO emergency_events (
        device_id, event_id, event_type, battery_percentage, received_at,
        location_available, latitude, longitude, accuracy_meters, location_source, state, created_at, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
      [
        record.device_id,
        record.event_id,
        record.event_type,
        record.battery_percentage,
        record.received_at,
        record.location_available,
        record.latitude ?? null,
        record.longitude ?? null,
        record.accuracy_meters ?? null,
        record.location_source ?? null,
        record.state,
        now,
        now,
      ]
    );

    this.persistToDisk();
    return this.findEmergencyEvent(record.device_id, record.event_id)!;
  }

  public updateEmergencyState(deviceId: string, eventId: string, newState: string): void {
    if (!this.db) return;
    const now = new Date().toISOString();
    this.db.run(
      'UPDATE emergency_events SET state = ?, updated_at = ? WHERE device_id = ? AND event_id = ?',
      [newState, now, deviceId, eventId]
    );
    this.persistToDisk();
  }

  public saveWebhookEvent(sourceType: string, userId?: string, groupId?: string, rawPayload?: string): void {
    if (!this.db) return;
    this.db.run(
      'INSERT INTO line_webhooks (source_type, user_id, group_id, raw_payload, received_at) VALUES (?, ?, ?, ?, ?)',
      [sourceType, userId || null, groupId || null, rawPayload || null, new Date().toISOString()]
    );
    this.persistToDisk();
  }
}

export const sqliteInstance = new SqliteDatabase();

export async function ensureDbReady(): Promise<void> {
  await sqliteInstance.ensureReady();
}

export const db = {
  prepare: (sql: string) => {
    return {
      run: () => {
        if (sql.includes('DELETE FROM emergency_events')) {
          sqliteInstance.clear();
        }
      },
    };
  },
};

export function findEmergencyEvent(deviceId: string, eventId: string): EmergencyRecord | undefined {
  return sqliteInstance.findEmergencyEvent(deviceId, eventId);
}

export function saveEmergencyEvent(record: Omit<EmergencyRecord, 'id' | 'created_at' | 'updated_at'>): EmergencyRecord {
  return sqliteInstance.saveEmergencyEvent(record);
}

export function updateEmergencyState(deviceId: string, eventId: string, newState: string): void {
  sqliteInstance.updateEmergencyState(deviceId, eventId, newState);
}

export function saveWebhookEvent(sourceType: string, userId?: string, groupId?: string, rawPayload?: string): void {
  sqliteInstance.saveWebhookEvent(sourceType, userId, groupId, rawPayload);
}
