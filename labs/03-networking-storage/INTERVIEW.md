# 03 — Networking & storage: interview questions

**Q: What's the difference between ClusterIP, NodePort, and LoadBalancer?**
ClusterIP is internal-only (default). NodePort exposes the Service on a fixed
port on every node (the lab's `30080` gateway). LoadBalancer asks the cloud
provider to provision a real LB that targets NodePorts. Every type builds on
the one below it — a LoadBalancer Service also has ClusterIP and NodePort.

Follow-ups: which type do databases inside a cluster use, and why?

**Q: Pods are ephemeral. How does a Service keep working?**
A Service selects pods by label and tracks readiness; an EndpointSlice
controller constantly rewrites the list of backend IPs as pods are created,
replaced, or deleted. kube-proxy/CNI always DNATs the stable Service IP to
whatever is currently Ready. The identity is stable; the membership isn't.

Follow-ups: what does `kubectl get endpoints <svc>` show right after you
delete every matching pod?

**Q: Why does a StatefulSet need a headless Service?**
Headless (`clusterIP: None`) disables proxy load-balancing so DNS answers
with individual pod IPs — that's how `postgres-0.postgres` resolves to one
specific, stable pod identity that follows its PVC. A load-balanced ClusterIP
would defeat the point of per-pod storage.

Follow-ups: what DNS name would the first postgres pod answer?

**Q: What does a PVC actually buy you over a hostPath?**
A PVC is a contract ("1Gi, RWO") bound at creation to a provisioned PV. When
the pod moves nodes the claim moves with it (attached to the new pod), while
hostPath would silently tie your data to one box forever. Even on kind the
`standard` storage class hides that wiring.

Follow-ups: what's the name of the PVC the postgres StatefulSet creates?

**Q: What do you lose when you delete a pod but keep its PVC?**
Nothing about storage — the data survives on the PV and the new `postgres-0`
binds the same claim. That's the whole point. You only lose data when the PVC,
the PV, or the underlying volume is deleted.

Follow-ups: how do you make that delete deliberately accidental-proof?

**Q: Why was ingress-nginx retired and what replaces it?**
It accumulated too much controller-specific behavior in annotations, and the
project's maintenance became unsustainable. Gateway API (Gateway + HTTPRoute +
a vendor controller) replaces it with typed, role-separated routing. Istio's
own Gateway/VirtualService in this repo is the mesh-native equivalent.

Follow-ups: name one Gateway API object that didn't exist in Ingress.

**Q: What checks should you run when an external caller can reach the cluster
but gets 503 from the app?**
Check the ingress/gateway pod logs, the Service's EndpointSlice (`<none>` =
selector bug), pod readiness (probes failing), and NetworkPolicies. 503 from
the LB means "no healthy backends" — a different failure than "no route" or
"connection refused."

Follow-ups: what's the fastest one-command check for "are there endpoints"?

**Q: What does `search app.svc.cluster.local` in resolv.conf do?**
It turns short names into namespace-qualified lookups, so `postgres` inside
ns `app` becomes `postgres.app.svc.cluster.local` then falls back to
`svc.cluster.local` and `cluster.local` if needed. It's why most apps can use
the sibling's short name and never build full names.

Follow-ups: what breaks when you use `svc.cluster.local` without the search?

**Q: NetworkPolicy default behavior — surprise factor?**
A namespace with *no* NetworkPolicy allows all traffic in and out; the moment
any policy selects a pod, that pod becomes isolated except for what you
explicitly allow. You can't have a partially-allowed policy — only listed
flows survive.

Follow-ups: which NetworkPolicy here isolates postgres?

**Q: What are the sub-fields of a PV claim the provisioner uses?**
`spec.resources.requests.storage` (size) and `accessModes`
(ReadWriteOnce/ReadWriteMany) plus the `storageClassName` that selects a
provisioner. On kind `standard` = local-path; on AWS this becomes EBS.

Follow-ups: what happens when a PVC asks for more than the StorageClass can
deliver?

**Q: When would you not use a StatefulSet?**
When replicas are fungible (stateless web tier), when you need independent
upgrades per pod (DaemonSet), or when you actually need unordered creation
(Job). The hacky StatefulSet-in-substitute for a Job is a common mistake.

Follow-ups: which K8s primitive replaces a CronTab?
