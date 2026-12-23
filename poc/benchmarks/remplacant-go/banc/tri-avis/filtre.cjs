// Filtre de npm (pacote) face à une archive inoffensive : un fichier, un lien symbolique interne, un lien sortant, un lien dur.
// Témoin : la même archive par tar seul doit créer au moins le lien interne.
const N = process.argv[2], D = process.argv[3], fs = require('fs'), p = require('path');
const tar = require(N + '/tar'), pacote = require(N + '/pacote');
const { Header } = tar;
const bloc = (o, corps = '') => { const h = new Header({ mode: 0o644, uid: 0, gid: 0, mtime: new Date(0), size: corps.length, ...o }); const b = Buffer.alloc(512); h.encode(b, 0); const c = Buffer.alloc(Math.ceil(corps.length / 512) * 512); c.write(corps); return Buffer.concat([b, c]); };
const a = Buffer.concat([bloc({ path: 'package/package.json', type: 'File' }, '{"name":"essai","version":"1.0.0"}'), bloc({ path: 'package/a.txt', type: 'File' }, 'a'),
  bloc({ path: 'package/interne', type: 'SymbolicLink', linkpath: 'a.txt' }), bloc({ path: 'package/sortant', type: 'SymbolicLink', linkpath: '../../temoin.txt' }),
  bloc({ path: 'package/dur', type: 'Link', linkpath: 'package/a.txt' }), Buffer.alloc(1024)]);
fs.mkdirSync(D + '/tar', { recursive: true }); fs.writeFileSync(D + '/e.tgz', require('zlib').gzipSync(a));
const liste = d => fs.readdirSync(d).map(f => f + (fs.lstatSync(p.join(d, f)).isSymbolicLink() ? ' -> ' + fs.readlinkSync(p.join(d, f)) : '')).sort();
(async () => { await tar.x({ file: D + '/e.tgz', cwd: D + '/tar', strip: 1 }); console.log('tar seul :', liste(D + '/tar'));
  await pacote.extract('file:' + D + '/e.tgz', D + '/pacote', { cache: D + '/cache' }); console.log('pacote   :', liste(D + '/pacote')); })();
