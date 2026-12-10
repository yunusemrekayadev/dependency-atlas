import { randomBytes } from 'node:crypto';
import { writeFile } from 'node:fs/promises';
import { setTimeout } from 'node:timers/promises';
import { openGraph } from './graph.mjs';

if (process.argv.includes('--prepare')) {
  const contents = [
    'ATLAS_GRAPH_URI=bolt://127.0.0.1:17687','ATLAS_GRAPH_USER=neo4j',
    'ATLAS_GRAPH_PASSWORD=' + randomBytes(24).toString('hex'),'ATLAS_GRAPH_DATABASE=neo4j',
    'ATLAS_ACCESS_KEY=' + randomBytes(32).toString('hex'),
    'ATLAS_PORT=8794','ATLAS_BIND=127.0.0.1',
  ].join('\n');
  try {
    await writeFile(new URL('.env',import.meta.url),contents+'\n',{flag:'wx',mode:0o600});
    console.log('Created the ignored local settings file.');
  } catch (error) {
    if (error.code !== 'EEXIST') throw error;
    console.log('Kept the existing local settings file.');
  }
} else {
  const graph = openGraph();
  try {
    for (let step=1;step<=45;step++) {
      try {
        await graph.configure();
        console.log('The Neo4j constraints are ready.');
        break;
      } catch (error) {
        if (step === 45 || !['ServiceUnavailable','SessionExpired'].includes(error.code)) throw error;
        await setTimeout(1000);
      }
    }
  } finally { await graph.close(); }
}
