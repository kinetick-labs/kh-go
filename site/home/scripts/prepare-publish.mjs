import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { projectRoot, readConfig, validateConfig, applyMetadata, printReport } from './release-tools.mjs';
try {
  const config = await readConfig();
  const report = await validateConfig(config);
  printReport(report);
  if (report.errors.length) {
    console.error('Release preparation stopped; index.html was not modified.');
    process.exitCode = 1;
  } else {
    const file = resolve(projectRoot, 'dist/index.html');
    const html = await readFile(file, 'utf8');
    await writeFile(file, applyMetadata(html, config.metadata), 'utf8');
    console.log('The share title, description, and any filled-in link/cover have been written to dist/index.html. After confirming the reminder and manual acceptance, you can upload all files in dist.');
  }
} catch (error) { console.error(`[Error] Publish preparation failed: ${error.message}`); process.exitCode = 1; }
