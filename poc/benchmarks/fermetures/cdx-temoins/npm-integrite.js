// Bornes restantes, huitième passe (01/12/2026) : lecture d'un cache de npm par empreinte, avec le cacache livré dans npm,
// sans rien écrire (memoize: false ; ni rm ni put).
// Usage : node npm-integrite.js <node_modules de npm> <dossier _cacache> <intégrité> [<intégrité témoin>]
//   - flux : cacache.get.stream.byDigest, la lecture que fait pacote pour une archive du cache (fetcher.js, l. 190 à 192) ;
//   - entier : cacache.get.byDigest (content/read.js, l. 12 à 35).
// Pour chaque lecture, une ligne : octets lus, ou code et message de l'erreur. Le chemin du cache est remplacé par <cache>.
'use strict'
const [nm, cache, integ, temoin] = process.argv.slice(2)
const cacache = require(nm + '/cacache')
const net = s => String(s).split(cache).join('<cache>')

function flux (i, nom) {
  return new Promise(resolve => {
    let n = 0
    const s = cacache.get.stream.byDigest(cache, i, { memoize: false })
    s.on('data', d => { n += d.length })
    s.on('end', () => resolve(`${nom} : flux lu en entier, ${n} octets, aucune erreur`))
    s.on('error', e => resolve(`${nom} : flux en erreur après ${n} octets, code ${e.code}, message « ${net(e.message)} »`))
  })
}

async function entier (i, nom) {
  try {
    const d = await cacache.get.byDigest(cache, i, { memoize: false })
    return `${nom} : lu, ${d.length} octets, aucune erreur`
  } catch (e) {
    return `${nom} : erreur, code ${e.code}, message « ${net(e.message)} »`
  }
}

(async () => {
  console.log(await flux(integ, 'intégrité donnée, flux'))
  console.log(await entier(integ, 'intégrité donnée, entier'))
  if (temoin) {
    console.log(await flux(temoin, 'intégrité témoin, flux'))
    console.log(await entier(temoin, 'intégrité témoin, entier'))
  }
})()
