// Contrôle statique de l'interface : aucune variable locale ne doit masquer une fonction globale
// (ex. « let t » dans une page qui appelle t('…') plus haut : « Cannot access 't' before initialization »).
import { readFileSync } from 'node:fs';
const files = ['app.js', 'i18n.js', 'calc.js'].map((f) => new URL('../client/public/js/' + f, import.meta.url));
let bad = 0;
for (const f of files) {
  const src = readFileSync(f, 'utf8');
  const tops = new Set([...src.matchAll(/^(?:export )?(?:async )?(?:function\s+(\w+)|(?:const|let|var)\s+(\w+))/gm)].map((m) => m[1] || m[2]));
  for (const m of src.matchAll(/^import \{([^}]+)\}/gm)) m[1].split(',').forEach((x) => tops.add(x.trim().split(/\s+as\s+/).pop()));
  src.split('\n').forEach((l, i) => {
    if (/^\S/.test(l)) return;
    for (const m of l.matchAll(/(?:const|let|var)\s+(?:(\w+)|\{([^}]*)\}|\[([^\]]*)\])/g)) {
      const names = m[1] ? [m[1]] : (m[2] || m[3]).split(',').map((x) => x.split(':').pop().split('=')[0].trim());
      for (const n of names) if (tops.has(n)) { bad++; console.log(`${f.pathname.split('/').pop()}:${i + 1} masque la fonction globale « ${n} »`); }
    }
  });
}
if (bad) { console.log(`ÉCHEC : ${bad} variable(s) locale(s) masquent une fonction globale`); process.exit(1); }
console.log('interface : aucune variable locale ne masque une fonction globale');
