// Shared command selection; Windows scripts retain their existing kubectl behavior.
export const kubectlCommand = process.platform !== 'win32'
  ? ['minikube', '-p', 'minikube', 'kubectl', '--'] : ['kubectl'];
export const kubectlArgs = ['--context', 'minikube', '-n', 'fixly'];
