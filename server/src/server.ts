import { config } from './config.js';
import { createApp } from './app.js';
import * as backup from './backup.js';
import * as updates from './updates.js';
import { closeBrowser } from './pdf.js';

const app = createApp();
app.listen(config.port, config.host, () => {
  console.log(`${new Date().toISOString()} Devis23 v${config.version} — http://${config.host}:${config.port}`);
  if (!config.disableJobs) {
    backup.startScheduler();
    updates.startScheduler();
  }
});
for (const sig of ['SIGINT', 'SIGTERM'] as const) process.on(sig, () => { void closeBrowser().finally(() => process.exit(0)); });
