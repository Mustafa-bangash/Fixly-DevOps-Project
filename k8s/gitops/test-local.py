#!/usr/bin/env python3
"""Disposable Flux/Helm integration fixture; never changes production trust or DB.
Requires tools.sh, install.sh and existing fixly-backend:k8s in Minikube.
Leaves failed fixtures for diagnosis; --cleanup explicitly removes only fixtures.
"""
import json,os,subprocess,tempfile,time,argparse
from pathlib import Path
import yaml
TOOLS=Path(os.environ.get('FIXLY_TOOLS_DIR','/tmp/fixly-tools'))
NS='fixly-gitops-test'; CONTROL='fixly-gitops'; NAME='fixly-fixture'
def run(*args,input=None,ok=True):
    p=subprocess.run([str(a) for a in args],input=input,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
    if ok and p.returncode: raise RuntimeError(p.stdout)
    return p.stdout

def k(*args,**kwargs): return run('minikube','-p','minikube','kubectl','--','--context','minikube',*args,**kwargs)
def apply(obj): return k('apply','-f','-',input=yaml.safe_dump_all(obj if isinstance(obj,list) else [obj]))
def get(kind,name,ns=CONTROL):return json.loads(k('-n',ns,'get',kind,name,'-o','json'))
def wait(predicate,label,timeout=150):
    end=time.monotonic()+timeout
    while time.monotonic()<end:
        if predicate(): print('PASS:',label,flush=True);return
        time.sleep(2)
    raise RuntimeError('Timeout: '+label)
def condition(obj,kind,status):return any(c['type']==kind and c['status']==status for c in obj.get('status',{}).get('conditions',[]))
def cleanup():
    k('-n',CONTROL,'delete','helmrelease',NAME,'--ignore-not-found','--wait=true')
    k('-n',CONTROL,'delete','ocirepository',NAME,'--ignore-not-found')
    k('-n',CONTROL,'delete','secret',NAME,'--ignore-not-found')
    k('delete','namespace',NS,'--ignore-not-found','--wait=true')
    run('docker','rm','-f',NAME+'-registry',ok=False)
    print('Fixture resources removed; production resources untouched')
def main():
    parser=argparse.ArgumentParser();parser.add_argument('--cleanup',action='store_true');args=parser.parse_args()
    if args.cleanup:cleanup();return
    # Before/after fingerprints are never emitted; detect credential/data ownership changes.
    before={r:k('-n','fixly','get',r,'-o','jsonpath={.metadata.uid}{.metadata.resourceVersion}') for r in ['secret/database-url','secret/backend-secrets','pvc/postgres-data']}
    registry='192.168.49.1:15000'
    run('docker','run','--rm','-d','--name',NAME+'-registry','-p',registry+':5000','registry:2')
    apply({'apiVersion':'v1','kind':'Namespace','metadata':{'name':NS}})
    policy=list(yaml.safe_load_all(Path('k8s/gitops/rbac.yaml').read_text()))
    # Copy only app namespace policy to disposable namespace. No production Role changes.
    for o in policy:
        if o['metadata']['namespace']=='fixly':
            o['metadata']['namespace']=NS;apply(o)
    env=os.environ.copy();env['COSIGN_PASSWORD']=''
    with tempfile.TemporaryDirectory(prefix='fixly-flux-test-') as tmp:
        tmp=Path(tmp);chart=tmp/'chart';(chart/'templates').mkdir(parents=True)
        subprocess.run([str(TOOLS/'cosign'),'generate-key-pair','--output-key-prefix',str(tmp/'test')],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        apply({'apiVersion':'v1','kind':'Secret','metadata':{'name':NAME,'namespace':CONTROL},'stringData':{'cosign.pub':(tmp/'test.pub').read_text()}})
        (chart/'Chart.yaml').write_text('apiVersion: v2\nname: fixly-fixture\nversion: 0.1.1\n')
        (chart/'values.yaml').write_text('migrationFail: false\ntestFail: false\nmarker: initial\n')
        (chart/'templates/marker.yaml').write_text('''apiVersion: v1
kind: ConfigMap
metadata:
  name: fixly-release-test
data:
  marker: {{ .Values.marker | quote }}
''')
        for hook,phase,flag in [('migration','pre-install,pre-upgrade','migrationFail'),('test','test','testFail')]:
            (chart/f'templates/{hook}.yaml').write_text('''apiVersion: batch/v1
kind: Job
metadata:
  name: fixture-HOOK-r{{ .Release.Revision }}
  annotations:
    helm.sh/hook: PHASE
    helm.sh/hook-delete-policy: hook-succeeded
spec:
  backoffLimit: 0
  activeDeadlineSeconds: 60
  template:
    spec:
      restartPolicy: Never
      automountServiceAccountToken: false
      containers:
        - name: check
          image: fixly-backend:k8s
          imagePullPolicy: Never
          command: [node, '-e', 'setTimeout(() => process.exit({{ if .Values.FLAG }}1{{ else }}0{{ end }}), 3000)']
          resources:
            requests: {cpu: 10m, memory: 32Mi}
            limits: {cpu: 100m, memory: 128Mi}
'''.replace('HOOK',hook).replace('PHASE',phase).replace('FLAG',flag))
        run(TOOLS/'helm','package',chart,'--destination',tmp)
        push=run(TOOLS/'helm','push',tmp/'fixly-fixture-0.1.1.tgz','oci://'+registry+'/fixture','--plain-http')
        digest=next(line.split(': ',1)[1] for line in push.splitlines() if line.startswith('Digest: '))
        source={'apiVersion':'source.toolkit.fluxcd.io/v1','kind':'OCIRepository','metadata':{'name':NAME,'namespace':CONTROL},'spec':{'interval':'10s','url':'oci://'+registry+'/fixture/fixly-fixture','insecure':True,'ref':{'tag':'0.1.1'},'layerSelector':{'mediaType':'application/vnd.cncf.helm.chart.content.v1.tar+gzip','operation':'copy'},'verify':{'provider':'cosign','secretRef':{'name':NAME}}}}
        apply(source)
        wait(lambda:condition(get('ocirepository',NAME),'SourceVerified','False'),'unsigned source rejected')
        subprocess.run([str(TOOLS/'cosign'),'sign','--yes','--key',str(tmp/'test.key'),'--tlog-upload=false','--allow-http-registry',registry+'/fixture/fixly-fixture@'+digest],env=env,check=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
        k('-n',CONTROL,'annotate','ocirepository',NAME,'reconcile.fluxcd.io/requestedAt='+str(time.time()),'--overwrite')
        wait(lambda:condition(get('ocirepository',NAME),'Ready','True'),'signed fixture source accepted (test key only)')
        hr=yaml.safe_load_all(Path('k8s/gitops/flux.yaml').read_text());hr=list(hr)[1]
        hr['metadata']['name']=NAME;hr['spec'].update(releaseName=NAME,targetNamespace=NS,interval='10s',timeout='90s',chartRef={'kind':'OCIRepository','name':NAME})
        hr['spec']['values']={'marker':'initial','migrationFail':False,'testFail':False}
        apply(hr)
        wait(lambda:condition(get('helmrelease',NAME),'Ready','True'),'Flux installs and runs migration + health hooks')
        # Drift repair must restore chart state without a Git write.
        k('-n',NS,'patch','configmap','fixly-release-test','--type=merge','-p','{"data":{"marker":"drift"}}')
        wait(lambda:get('configmap','fixly-release-test',NS)['data']['marker']=='initial','Flux repairs configuration drift')
        hr['spec']['values'].update(marker='must-not-apply',migrationFail=True);apply(hr)
        wait(lambda:condition(get('helmrelease',NAME),'Stalled','True'),'failed migration stalls release')
        assert get('configmap','fixly-release-test',NS)['data']['marker']=='initial'
        print('PASS: failed pre-upgrade migration prevented resource update',flush=True)
        hr['spec']['values'].update(marker='test-failure',migrationFail=False,testFail=True);apply(hr)
        wait(lambda:condition(get('helmrelease',NAME),'Stalled','True') and get('configmap','fixly-release-test',NS)['data']['marker']=='test-failure','failed health hook stalls release without schema rollback')
        hr['spec']['values'].update(marker='recovered',testFail=False);apply(hr)
        wait(lambda:condition(get('helmrelease',NAME),'Ready','True') and get('configmap','fixly-release-test',NS)['data']['marker']=='recovered','reviewed corrected release recovers')
    after={r:k('-n','fixly','get',r,'-o','jsonpath={.metadata.uid}{.metadata.resourceVersion}') for r in before}
    assert before==after
    print('PASS: existing credential/PVC object identities and versions preserved',flush=True)
    cleanup()
if __name__=='__main__':main()
