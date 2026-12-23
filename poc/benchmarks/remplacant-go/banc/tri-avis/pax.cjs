// Une entrée FICHIER qui porte un linkpath PAX passe le filtre de npm. Petites tailles : ni épuisement de mémoire, ni attente longue.
const N = process.argv[2], D = process.argv[3], cas = process.argv[4], fs = require('fs');
const tar = require(N + '/tar'), pacote = require(N + '/pacote');
const bloc = (o, c = '') => { const h = new tar.Header({ mode: 0o644, uid: 0, gid: 0, mtime: new Date(0), size: Buffer.byteLength(c), ...o }); const b = Buffer.alloc(512); h.encode(b, 0); const d = Buffer.alloc(Math.ceil(Buffer.byteLength(c) / 512) * 512); d.write(c); return Buffer.concat([b, d]); };
const rec = (k, v) => { const s = ` ${k}=${v}\n`; let n = s.length + 1; while (String(n).length + s.length !== n) n = String(n).length + s.length; return n + s; };
const lien = { temoin: null, blocage: 'package/a', ancetre: 'a', descendant: 'a/b/c.txt/d', profond: 'a/'.repeat(4000) + 'b' }[cas];
const fic = [bloc({ path: 'package/package.json', type: 'File' }, '{"name":"essai","version":"1.0.0"}')];
if (lien) fic.push(bloc({ path: 'PaxHeader/x', type: 'ExtendedHeader' }, rec('linkpath', lien)));
fic.push(bloc({ path: 'package/a/b/c.txt', type: 'File' }, 'c'), bloc({ path: 'package/fin.txt', type: 'File' }, 'fin'), Buffer.alloc(1024));
fs.mkdirSync(D, { recursive: true }); fs.writeFileSync(`${D}/${cas}.tgz`, require('zlib').gzipSync(Buffer.concat(fic)));
const t = Date.now(); let fini = false;
const dire = e => console.log(`${cas} : ${e}, ${Date.now() - t} ms, tas au plus haut ${Math.round(process.resourceUsage().maxRSS / 1024)} Mo, fin.txt ${fs.existsSync(`${D}/${cas}/fin.txt`)}`);
setTimeout(() => { if (!fini) { dire('BLOQUÉ (5 s)'); process.exit(0); } }, 5000).unref?.();
process.on('exit', () => { if (!fini) dire('processus sorti sans finir l\'extraction'); });
pacote.extract(`file:${D}/${cas}.tgz`, `${D}/${cas}`, { cache: `${D}/cache-${cas}` }).then(() => { fini = true; dire('fini'); }, e => { fini = true; dire('erreur ' + e.code); });
