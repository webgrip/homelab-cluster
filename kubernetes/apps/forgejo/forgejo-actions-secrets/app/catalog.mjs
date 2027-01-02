import { readFileSync } from 'node:fs'

const forge = 'http://forgejo-http.forgejo.svc.cluster.local:3000'
const read = path => readFileSync(path, 'utf8').trim()
const service = '/var/run/secrets/kubernetes.io/serviceaccount'
const semver = /^v?\d+\.\d+\.\d+$/
const metal = /^v\d+\.\d+\.\d+-kata\d+\.\d+\.\d+-webgrip\.\d+$/
async function get(path, authorization, accept = 'application/json') {
  const response = await fetch(forge + path, {
    headers: { authorization, accept }, redirect: 'error', signal: AbortSignal.timeout(20000)
  })
  if (!response.ok) throw new Error(path + ' HTTP ' + response.status)
  return response
}

async function images(name, pattern) {
  const [owner, image] = name.split('/')
  const packages = await (await get('/api/v1/packages/' + owner + '?type=container&q=' + image + '&limit=50', 'token ' + read('/pull/token'))).json()
  const published = packages.some(pkg => pkg.name === image)
  console.log(name, published ? 'listed' : 'no matching package listed')
  const auth = 'Basic ' + Buffer.from(read('/pull/username') + ':' + read('/pull/token')).toString('base64')
  const {token} = await (await get('/v2/token?scope=repository:' + name + ':pull', auth)).json()
  if (!token) throw new Error('No registry access for ' + name)
  const bearer = 'Bearer ' + token
  const root = '/v2/' + name
  const {tags} = await (await get(root + '/tags/list?n=1000', bearer)).json()
  const releases = []
  for (const version of tags.filter(tag => pattern.test(tag)).slice(-100)) {
    const response = await get(root + '/manifests/' + version, bearer,
      'application/vnd.oci.image.index.v1+json, application/vnd.oci.image.manifest.v1+json, application/vnd.docker.distribution.manifest.list.v2+json, application/vnd.docker.distribution.manifest.v2+json')
    const digest = response.headers.get('docker-content-digest')
    await response.body.cancel()
    if (!/^sha256:[a-f0-9]{64}$/.test(digest)) throw new Error('Missing digest for ' + name)
    releases.push({version, digest})
  }
  return releases
}

const sources = {
  instructions: async () => {
    const tags = await (await get('/api/v1/repos/webgrip/agent-instructions/tags?limit=50', 'token ' + read('/tags/FORGEJO_TOKEN'))).json()
    return tags.filter(tag => /^v\d+\.\d+\.\d+$/.test(tag.name)).map(tag => ({version: tag.name}))
  },
  release: () => images('webgrip/semantic-release', semver),
  installer: () => images('webgrip-talos/installer-unfold-metal', metal),
  disk: () => images('webgrip-talos/disk-unfold-metal', metal)
}
const catalog = {}
for (const [source, collect] of Object.entries(sources)) {
  try {
    const releases = await collect()
    if (!releases.length) throw new Error('No published versions')
    catalog[source] = {releases}
    console.log(source, releases.length)
  } catch (error) {
    console.error(source, error.message)
  }
}
if (!Object.keys(catalog).length) process.exit(1)
const name = 'unfold-renovate-catalog'
const response = await fetch('https://kubernetes.default.svc/api/v1/namespaces/forgejo/secrets/' + name + '?fieldManager=catalog', {
  method: 'PATCH', redirect: 'error', signal: AbortSignal.timeout(15000),
  headers: { authorization: 'Bearer ' + read(service + '/token'), 'content-type': 'application/apply-patch+yaml' },
  body: JSON.stringify({apiVersion: 'v1', kind: 'Secret', metadata: {name, namespace: 'forgejo'},
    data: {catalog: Buffer.from(JSON.stringify(catalog)).toString('base64')}})
})
if (!response.ok) throw new Error('Catalog publication HTTP ' + response.status)
