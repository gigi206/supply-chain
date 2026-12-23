// liste, à la sortie, les paquets de npm réellement chargés par ce processus
const fs = require('fs'), p = require('path');
process.on('exit', () => { const s = new Set(); for (const f of Object.keys(require.cache)) { const i = f.lastIndexOf('/npm/node_modules/'); if (i < 0) continue; s.add(f.slice(i + 18)); }
  fs.appendFileSync(process.env.CHARGES, [...s].sort().join('\n') + '\n'); });
