import { randomUUID } from 'node:crypto';
import neo4j from 'neo4j-driver';
import { Problem } from './protocol.mjs';

const constraints = [
  'CREATE CONSTRAINT atlas_project IF NOT EXISTS FOR (p:Project) REQUIRE p.name IS UNIQUE',
  'CREATE CONSTRAINT atlas_snapshot IF NOT EXISTS FOR (s:Snapshot) REQUIRE s.id IS UNIQUE',
  'CREATE CONSTRAINT atlas_package IF NOT EXISTS FOR (p:Package) REQUIRE (p.snapshot,p.name) IS UNIQUE',
  'CREATE INDEX atlas_history IF NOT EXISTS FOR (s:Snapshot) ON (s.project,s.createdAt)',
];
const summary = '.id, .project, .label, .fingerprint, .createdAt, .packageCount, .edgeCount';
const readTimeout = { timeout:6500 };

export function openGraph(env = process.env) {
  const uri = env.ATLAS_GRAPH_URI;
  if (!uri || !env.ATLAS_GRAPH_USER || !env.ATLAS_GRAPH_PASSWORD) throw new Error('Configure Neo4j credentials.');
  const driver = neo4j.driver(uri,neo4j.auth.basic(env.ATLAS_GRAPH_USER,env.ATLAS_GRAPH_PASSWORD),{
    disableLosslessIntegers: true, connectionTimeout:2500, connectionAcquisitionTimeout:4000,
    maxConnectionPoolSize:8, maxTransactionRetryTime:3500,
  });
  const database = env.ATLAS_GRAPH_DATABASE ?? 'neo4j';
  async function session(action) {
    const current = driver.session({database});
    try { return await action(current); }
    finally { await current.close(); }
  }
  function read(action) { return session((entry)=>entry.executeRead(action,readTimeout)); }
  return {
    async configure() {
      await session(async (entry)=>{
        for (const command of constraints) await entry.run(command);
      });
    },
    async catalog() {
      return read(async (tx)=>{
        const result = await tx.run(`
          MATCH (s:Snapshot)
          RETURN s { ${summary} } AS snapshot
          ORDER BY s.createdAt DESC, s.id DESC LIMIT 100`);
        return result.records.map((record)=>record.get('snapshot'));
      });
    },
    async import(input) {
      const { packages,...metadata } = input;
      const edges = packages.flatMap((pkg)=>pkg.dependencies.map((target)=>({from:pkg.name,to:target})));
      const token = randomUUID();
      return session((entry)=>entry.executeWrite(async (tx)=>{
        const response = await tx.run(`
          MERGE (project:Project {name:$project})
          MERGE (s:Snapshot {id:$id})
          ON CREATE SET s += $metadata, s.createdAt = $createdAt, s.importToken = $token
          MERGE (project)-[:HAS_SNAPSHOT]->(s)
          RETURN s { ${summary} } AS snapshot, coalesce(s.importToken = $token,false) AS created`,
          { project:metadata.project,id:metadata.id,metadata,token,createdAt:new Date().toISOString() });
        const record = response.records[0];
        if (record.get('created')) {
          await tx.run(`
            MATCH (s:Snapshot {id:$id})
            UNWIND $packages AS pkg
            CREATE (p:Package {snapshot:$id,name:pkg.name,version:pkg.version,kind:pkg.kind})
            CREATE (s)-[:CONTAINS]->(p)`,{ id:metadata.id,packages });
          await tx.run(`
            UNWIND $edges AS edge
            MATCH (source:Package {snapshot:$id,name:edge.from}), (target:Package {snapshot:$id,name:edge.to})
            CREATE (source)-[:DEPENDS_ON]->(target)`,{ id:metadata.id,edges });
          await tx.run('MATCH (s:Snapshot {id:$id}) REMOVE s.importToken',{id:metadata.id});
        }
        return record.get('snapshot');
      },{timeout:9000}));
    },
    async snapshot(id) {
      return read(async (tx)=>{
        const result = await tx.run(`
          MATCH (s:Snapshot {id:$id})-[:CONTAINS]->(pkg:Package)
          OPTIONAL MATCH (pkg)-[:DEPENDS_ON]->(needed:Package)
          WITH s,pkg,needed ORDER BY needed.name
          WITH s,pkg,collect(needed.name) AS dependencies ORDER BY pkg.name
          RETURN s { ${summary} } AS snapshot,
                 collect(pkg {.name,.version,.kind,dependencies}) AS packages`,{id});
        const record = result.records[0];
        if (!record) throw new Problem(404,'missing');
        return {...record.get('snapshot'),packages:record.get('packages')};
      });
    },
    async impact(id,target) {
      return read(async (tx)=>{
        const exists = await tx.run(`MATCH (node:Package {snapshot:$id,name:$target}) RETURN node.name`,{id,target});
        if (!exists.records.length) throw new Problem(404,'missing');
        const result = await tx.run(`
          MATCH (target:Package {snapshot:$id,name:$target})
          MATCH (source:Package {snapshot:$id}) WHERE source <> target
          CALL (source,target) {
            MATCH path = SHORTEST 1 (source)-[:DEPENDS_ON]->+(target)
            RETURN path
          }
          RETURN source.name AS name, length(path) AS distance, [node IN nodes(path) | node.name] AS path
          ORDER BY distance,name`,{id,target});
        return result.records.map((record)=>record.toObject());
      });
    },
    close:()=>driver.close(),
  };
}
