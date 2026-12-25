// Browser-side T03 reference. Never calls the device.
function preview(c, row) {
  const n = row.data;
  if (n.type === 'condition') {
    const actual = row.vars[n.varName];
    let value = n.varValue;
    if (typeof value === 'string') {
      const s = value.trim().toLowerCase();
      if (s === 'true' || s === 'false') value = s === 'true';
      else if (/^[+-]?(?:\d+\.?\d*|\.\d+)(?:e[+-]?\d+)?$/.test(s)) value = Number(s);
    }
    const numeric = typeof actual === 'number' && typeof value === 'number';
    const pass = {
      exists: actual != null && actual !== false, '==': actual === value,
      '!=': actual !== value, '>=': numeric && actual >= value, '<=': numeric && actual <= value,
      '>': numeric && actual > value, '<': numeric && actual < value
    }[n.varOp];
    return {edges:[n.trueNext,n.falseNext], next:pass?n.trueNext:n.falseNext, events:[]};
  }
  if (n.type === 'choice') {
    const edges = n.options.map(o => o.next);
    if (n.timeoutNext) edges.push(n.timeoutNext);
    return {edges};
  }
  if (n.type === 'system_action') {
    const id = c.legacy[n.type + '/' + n.actionType];
    const events = [];
    if (id === 'device.pulse') {
      events.push('pulse');
      if (n.actionParam || n.text) events.push(n.actionParam || n.text);
    } else if (id === 'signal.decrement') events.push('decrement');
    else if (id === 'signal.interference') events.push(id);
    else throw new Error('Legacy action outside probe scope');
    return {edges:[n.next],next:n.next,events};
  }
  const obj = x => !!x && typeof x === 'object' && !Array.isArray(x);
  if (n.type !== c.nodeType || Object.keys(n).some(k => !c.fields.includes(k))) return {error:'field'};
  if (typeof n.capability !== 'string' || !Object.hasOwn(c.capabilities,n.capability)) return {error:'unknown'};
  const spec = c.capabilities[n.capability];
  if (spec.status === 'legacyOnly') return {error:'legacyOnly'};
  const t = n.timeoutMs;
  const [min,max] = c.timeoutRangeMs;
  if (spec.mode === 'await' ? !(Number.isInteger(t) && t >= min && t <= max) : 'timeoutMs' in n)
    return {error:'timeout'};
  if (!obj(n.params) || Object.keys(n.params).some(k => !Object.hasOwn(spec.params,k)))
    return {error:'parameter'};
  for (const [key,def] of Object.entries(spec.params)) {
    const v = Object.hasOwn(n.params,key) ? n.params[key] : def.default;
    if (def.kind === 'bool' ? typeof v !== 'boolean' :
        typeof v !== 'string' || !/^[A-Za-z0-9_-]{1,64}$/.test(v)) return {error:'parameter'};
  }
  const allowed = spec.results.filter(k => !spec.requiresTrue?.[k] || n.params[spec.requiresTrue[k]] === true);
  if (!obj(n.routes) || !Object.keys(n.routes).length || Object.keys(n.routes).some(k => !allowed.includes(k)))
    return {error:'route'};
  const edges = allowed.filter(k => Object.hasOwn(n.routes,k)).map(k => n.routes[k]);
  edges.push(n.fallback);
  if (edges.some(k => typeof k !== 'string' || !row.targets.includes(k))) return {error:'target'};
  if (!allowed.includes(row.result)) return {error:'result'};
  return {edges,next:n.routes[row.result] ?? n.fallback};
}

function compareBrowser(input) {
  return input.rows.map(row => {
    const n = row.data;
    const result = preview(input.catalog,row);
    const old = {};
    if (n.type === 'condition') old.next = evalCondition(n,row.vars) ? n.trueNext : n.falseNext;
    if (n.type !== input.catalog.nodeType) {
      const nodes = Object.fromEntries(row.targets.map(k => [k,true]));
      old.edges = getNodeOutEdges('fixture',n,nodes).map(e => e.to);
    }
    return {result,old};
  });
}
