# Platform engineering course

[Repository](../README.md) · **[Start 01 · Docker →](01-docker/README.md)**

Follow one Incident API from a Docker image to Kubernetes, a GitOps rollout and an on-call incident. Work through each module in three steps:

1. **Theory:** Read the explanation and trace the example in the repository.
2. **MCQs:** Pick one answer before expanding its explanation. Record your score out of five. Revisit concepts you missed.
3. **Practical:** Run one exercise at a time. Predict the result, compare it with your output and complete the checklist. The last link takes you to the next module.

## Course map

| Module | 1 · Theory | 2 · Quiz | 3 · Practical |
|---|---|---|---|
| [01 · Docker](01-docker/README.md) | [Images, layers and volumes](01-docker/THEORY.md) | [MCQs](01-docker/MCQ.md) | [Build and run the API](01-docker/PRACTICAL.md) |
| [02 · Kubernetes core](02-kubernetes-core/README.md) | [Pods and controllers](02-kubernetes-core/THEORY.md) | [MCQs](02-kubernetes-core/MCQ.md) | [Replace a Pod](02-kubernetes-core/PRACTICAL.md) |
| [03 · Networking and storage](03-networking-storage/README.md) | [Service discovery and volumes](03-networking-storage/THEORY.md) | [MCQs](03-networking-storage/MCQ.md) | [Test database persistence](03-networking-storage/PRACTICAL.md) |
| [04 · Security and scheduling](04-security-scheduling/README.md) | [Probes, resources and access](04-security-scheduling/THEORY.md) | [MCQs](04-security-scheduling/MCQ.md) | [Diagnose a failed workload](04-security-scheduling/PRACTICAL.md) |
| [05 · Helm and Kustomize](05-helm-kustomize/README.md) | [Charts and overlays](05-helm-kustomize/THEORY.md) | [MCQs](05-helm-kustomize/MCQ.md) | [Roll back a release](05-helm-kustomize/PRACTICAL.md) |
| [06 · Terraform and GitOps](06-terraform-gitops/README.md) | [State and reconciliation](06-terraform-gitops/THEORY.md) | [MCQs](06-terraform-gitops/MCQ.md) | [Detect and repair drift](06-terraform-gitops/PRACTICAL.md) |
| [07 · Observability](07-observability/README.md) | [Metrics, alerts and traces](07-observability/THEORY.md) | [MCQs](07-observability/MCQ.md) | [Investigate an alert](07-observability/PRACTICAL.md) |
| [08 · Istio](08-istio/README.md) | [Traffic routing and mTLS](08-istio/THEORY.md) | [MCQs](08-istio/MCQ.md) | [Measure a canary rollout](08-istio/PRACTICAL.md) |
| [09 · AI inference](09-ai-inference/README.md) | [Model serving and latency](09-ai-inference/THEORY.md) | [MCQs](09-ai-inference/MCQ.md) | [Benchmark incident summaries](09-ai-inference/PRACTICAL.md) |
| [10 · Incident response](10-capstone/README.md) | [Triage and mitigation](10-capstone/THEORY.md) | [MCQs](10-capstone/MCQ.md) | [Resolve a simulated outage](10-capstone/PRACTICAL.md) |
| [11 · Policy and secrets](11-policy-secrets/README.md) | [Admission and secret rotation](11-policy-secrets/THEORY.md) | [MCQs](11-policy-secrets/MCQ.md) | [Enforce policy and sync a secret](11-policy-secrets/PRACTICAL.md) |

## Before your first practical

Run `make doctor` from the repository root. Use the [setup instructions](../README.md#quickstart) for missing tools. Run lab commands from the repo root unless an exercise changes directory.

Use a disposable local environment. Module 02 can replace the `lab` cluster. Before changing Kubernetes resources, run `kubectl config current-context` and stop unless it prints `kind-lab`. Keep the [OCI cluster](../oracle/README.md) separate. Never run failure drills there or commit credentials in your notes.

## Save your place

Bookmark the current page or copy this line into your own notes after each session. The checkboxes in each module are for manual tracking in a Markdown editor.

```text
Module: 01 Docker | Step: Theory | Score: —/5 | Last exercise: — | Next: Images and containers
```

After module 11, practise [interview questions](../interview/questions.md) and [policy and secrets questions](../interview/questions-policy-secrets.md).
