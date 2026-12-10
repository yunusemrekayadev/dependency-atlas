import { createHash, timingSafeEqual } from 'node:crypto';

export const bodyLimit = 1_600_000;
const maxPackages = 512;
const maxEdges = 12000;
const types = new Set(['root','direct','dev','transitive']);
const namePattern = /^[a-z][a-z0-9_]{0,79}$/;
const versionPattern = /^[0-9A-Za-z][0-9A-Za-z.+-]{0,95}$/;
const labelPattern = /^[\p{L}\p{N}][\p{L}\p{N} ._+()\-]{0,47}$/u;
export const nameOk = (value) => typeof value === 'string' && namePattern.test(value);
export const idOk = (value) => typeof value === 'string' && /^[a-f0-9]{64}$/.test(value);
const sha = (value) => createHash('sha256').update(value).digest();

export class Problem extends Error {
  constructor(status, code) {
    super(code);
    this.status = status;
    this.code = code;
  }
}

export function authorize(key) {
  if (!idOk(key)) throw new Error('ATLAS_ACCESS_KEY must be 64 lowercase hexadecimal digits.');
  const expected = sha('Bearer ' + key);
  return (header) => {
    if (typeof header !== 'string' || !timingSafeEqual(sha(header),expected)) throw new Problem(401,'unauthorized');
  };
}

function invalid() { throw new Problem(400,'invalid'); }
function bounded(value,max) { return Array.isArray(value) && value.length <= max; }

export function importInput(input) {
  const label = typeof input?.label === 'string' ? input.label.trim().normalize('NFC') : null;
  const graph = input?.export;
  if (!label || !labelPattern.test(label) || !nameOk(graph?.root) ||
      !bounded(graph.packages,maxPackages) || !graph.packages.length) invalid();
  const names = new Set();
  let edgeCount = 0;
  const packages = graph.packages.map((entry) => {
    if (!entry || !nameOk(entry.name) || names.has(entry.name) || !types.has(entry.kind) ||
        typeof entry.version !== 'string' || !versionPattern.test(entry.version) ||
        !bounded(entry.dependencies,maxPackages) || entry.dependencies.some((name) => !nameOk(name)) ||
        ((entry.kind === 'root') !== (entry.name === graph.root))) invalid();
    names.add(entry.name);
    const dependencies = [...new Set(entry.dependencies)].sort();
    edgeCount += dependencies.length;
    return {name:entry.name,version:entry.version,kind:entry.kind,dependencies};
  }).sort((a,b)=>a.name.localeCompare(b.name,'en'));
  if (edgeCount > maxEdges || !names.has(graph.root) || packages.some((entry) =>
    entry.dependencies.some((name)=>name === entry.name || !names.has(name)))) invalid();
  const fingerprint = sha(JSON.stringify({project:graph.root,packages})).toString('hex');
  const id = sha(JSON.stringify([graph.root,label,fingerprint])).toString('hex');
  return {id,project:graph.root,label,fingerprint,packageCount:packages.length,edgeCount,packages};
}
