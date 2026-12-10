import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { openGraph } from './graph.mjs';
import { importInput } from './protocol.mjs';
import { createApi } from './server.mjs';

const key=randomBytes(32).toString('hex');
const fixture=async(version)=>JSON.parse(await readFile(new URL('../assets/demo/v'+version+'.json',import.meta.url),'utf8'));
async function start(t,graph) {
  const server=createApi(graph,key);
  server.listen(0,'127.0.0.1');
  await once(server,'listening');
  t.after(()=>new Promise((resolve)=>server.close(resolve)));
  return async(path,data,token=key)=>{
    const response=await fetch('http://127.0.0.1:'+server.address().port+path,{
      method:data===undefined?'GET':'POST',headers:{ authorization:'Bearer '+token,'content-type':'application/json'},
      body:JSON.stringify(data),
    });
    return {status:response.status,...await response.json()};
  };
}

test('validates a single root, unique names, and dependency endpoints',async()=>{
  const graph=await fixture(2);
  assert.throws(()=>importInput({label:'Release',export:{...graph,root:['workspace']}}),{status:400});
  assert.throws(()=>importInput({label:'<invalid>',export:graph}),{status:400});
  for(const packages of [
    [...graph.packages,graph.packages[0]],
    graph.packages.map((item,index)=>index?item:{...item,dependencies:['missing']}),
    graph.packages.map((item,index)=>index?item:{...item,dependencies:[item.name]}),
    graph.packages.map((item,index)=>index?item:{...item,kind:'dev'}),
  ]) assert.throws(()=>importInput({label:'Release',export:{...graph,packages}}),{status:400});
  const reverse={...graph,packages:[...graph.packages].reverse().map((item)=>({
    ...item,dependencies:[...item.dependencies].reverse(),
  }))};
  assert.deepEqual(importInput({label:'Release',export:graph}),importInput({label:'Release',export:reverse}));
});

test('authenticates routes before reading or modifying the catalog',async(t)=>{
  const request=await start(t,{
    catalog(){ throw new Error('Unauthorized request reached Neo4j'); },
    import(){ throw new Error('Invalid request reached Neo4j'); },
  });
  assert.equal((await request('/health',undefined,'x')).status,200);
  assert.equal((await request('/v1/session',undefined,'x')).status,401);
  assert.equal((await request('/v1/session')).status,200);
  assert.equal((await request('/v1/snapshots',undefined,'x')).status,401);
  assert.equal((await request('/v1/import',{label:'missing graph'})).status,400);
});

test('stores a revision once under concurrent import and scopes shortest paths to that revision',
  {skip:process.env.ATLAS_LIVE_TEST!=='1',timeout:65000},async(t)=>{
    const graph=openGraph();
    t.after(()=>graph.close());
    const request=await start(t,graph);
    const run=randomBytes(5).toString('hex');
    const previous=await fixture(1);
    const latest=await fixture(2);
    const old=await request('/v1/import',{label:'baseline '+run,export:previous});
    assert.equal(old.status,200);
    const candidates=await Promise.all(Array.from({length:4},()=>request('/v1/import',{label:'current '+run,export:latest})));
    const snapshot=candidates[0].snapshot;
    for(const value of candidates) {
      assert.equal(value.status,200);
      assert.deepEqual(value.snapshot,snapshot);
    }
    assert.notEqual(snapshot.fingerprint,old.snapshot.fingerprint);
    const detail=await request('/v1/snapshots/'+snapshot.id);
    assert.equal(detail.snapshot.packages.length,latest.packages.length);
    const next=await request('/v1/snapshots/'+snapshot.id+'/impact?target=wire_codec');
    const prior=await request('/v1/snapshots/'+old.snapshot.id+'/impact?target=wire_codec');
    assert.equal(next.status,200);
    assert.equal(prior.status,200);
    assert.deepEqual(next.hits.find((hit)=>hit.name==='dispatch_client'),{
      name:'dispatch_client',distance:1,path:['dispatch_client','wire_codec'],
    });
    assert.equal(prior.hits.find((hit)=>hit.name==='dispatch_client').distance,2);
    assert.equal(next.hits.filter((hit)=>hit.name===latest.root).length,1);
    assert.equal((await request('/v1/snapshots/'+snapshot.id+'/impact?target=missing')).status,404);
    const index=await request('/v1/snapshots');
    assert.equal(index.snapshots.filter((item)=>item.id===snapshot.id).length,1);
  });
