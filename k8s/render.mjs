// Input is kubectl-converted JSON, output contains no secret values.
let input = '';
for await (const chunk of process.stdin) input += chunk;
const manifest = JSON.parse(input);
const container = manifest.spec.template.spec.containers[0];
container.image = process.argv[2];
container.imagePullPolicy = process.env.FIXLY_REMOTE === '1' ? 'IfNotPresent' : 'Never';
if (manifest.kind === 'Deployment') {
  manifest.spec.template.metadata.annotations = { ...manifest.spec.template.metadata.annotations, 'fixly.dev/revision': process.env.FIXLY_REVISION };
}
console.log(JSON.stringify(manifest));
