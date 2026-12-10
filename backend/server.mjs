import { createServer } from 'node:http';
import { pathToFileURL } from 'node:url';
import { openGraph } from './graph.mjs';
import { authorize,bodyLimit,idOk,importInput,nameOk,Problem } from './protocol.mjs';

async function readJson(req) {
  if (req.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json') {
    throw new Problem(415,'invalid');
  }
  if (Number(req.headers['content-length']) > bodyLimit) throw new Problem(413,'tooLarge');
  let length=0;
  const chunks=[];
  for await (const chunk of req) {
    length+=chunk.length;
    if (length>bodyLimit) throw new Problem(413,'tooLarge');
    chunks.push(chunk);
  }
  try { return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks))); }
  catch { throw new Problem(400,'invalid'); }
}

export function createApi(graph,key) {
  const authenticate=authorize(key);
  return createServer({headersTimeout:6500,requestTimeout:17000},async(req,res)=>{
    function send(status,body) {
      if (res.destroyed) return;
      res.writeHead(status,{'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store',
        'X-Content-Type-Options':'nosniff'});
      res.end(JSON.stringify(body));
    }
    try {
      const url=new URL(req.url,'http://localhost');
      if (req.method==='GET' && url.pathname==='/health') return send(200,{ok:true});
      authenticate(req.headers.authorization);
      if (req.method==='GET' && url.pathname==='/v1/session') return send(200,{ok:true});
      if (req.method==='GET' && url.pathname==='/v1/snapshots') {
        return send(200,{snapshots:await graph.catalog()});
      }
      if (req.method==='POST' && url.pathname==='/v1/import') {
        return send(200,{snapshot:await graph.import(importInput(await readJson(req)))});
      }
      const match=/^\/v1\/snapshots\/([a-f0-9]+)(\/impact)?$/.exec(url.pathname);
      if (req.method==='GET' && match && idOk(match[1])) {
        if (!match[2]) return send(200,{snapshot:await graph.snapshot(match[1])});
        const target=url.searchParams.get('target');
        if (!nameOk(target) || url.searchParams.getAll('target').length!==1) throw new Problem(400,'invalid');
        return send(200,{hits:await graph.impact(match[1],target)});
      }
      return send(404,{code:'missing'});
    } catch (error) {
      if (error instanceof Problem) return send(error.status,{code:error.code});
      console.error('Atlas request failed',{type:error?.constructor?.name,code:error?.code});
      return send(503,{code:'unavailable'});
    }
  });
}

if (process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const graph=openGraph();
  const server=createApi(graph,process.env.ATLAS_ACCESS_KEY);
  server.listen(Number(process.env.ATLAS_PORT??8794),process.env.ATLAS_BIND??'127.0.0.1',
    ()=>console.log('Dependency Atlas API is listening.'));
  for (const signal of ['SIGTERM','SIGINT']) {
    process.once(signal,()=>server.close(()=>{void graph.close();}));
  }
}
