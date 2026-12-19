import { MongoClient } from 'mongodb';
import pg from 'pg';
import { z } from 'zod';
import { createApp } from './app.ts';
import { createEventWriter } from './events.ts';

const config = z.object({
  HOST: z.string().min(1).default('127.0.0.1'),
  PORT: z.coerce.number().int().min(1).max(65_535).default(3000),
  DATABASE_URL: z.string().regex(/^postgres(?:ql)?:\/\//),
  MONGODB_URI: z.string().regex(/^mongodb(?:\+srv)?:\/\//),
  MONGODB_DATABASE: z.string().min(1).default('interview_trainer'),
}).parse(process.env);

const db = new pg.Pool({ connectionString: config.DATABASE_URL, connectionTimeoutMillis: 5_000 });
db.on('error', (error) => console.error('Idle PostgreSQL connection failed', error));

const mongo = new MongoClient(config.MONGODB_URI, {
  connectTimeoutMS: 2_000,
  serverSelectionTimeoutMS: 2_000,
  socketTimeoutMS: 2_000,
  waitQueueTimeoutMS: 2_000,
  writeConcern: { w: 1 },
});
const app = createApp(db, createEventWriter(mongo, config.MONGODB_DATABASE));
const server = app.listen(config.PORT, config.HOST, (error?: Error) => {
  if (error) {
    console.error('Server failed to start', error);
    process.exitCode = 1;
    return;
  }
  console.log(`Interview trainer listening at http://${config.HOST}:${config.PORT}`);
});

function shutdown() {
  server.close(async () => {
    await Promise.all([db.end(), mongo.close()]);
  });
}

process.once('SIGINT', shutdown);
process.once('SIGTERM', shutdown);
