import { app } from './app';
import { config } from './config';
import { ensureDbReady } from './models/db';

async function startServer() {
  await ensureDbReady();
  app.listen(config.port, config.host, () => {
    console.log(`[SafeBelt Backend] Server running on http://${config.host}:${config.port} in ${config.env} mode`);
  });
}

startServer();
