# Failure scenarios

Your job: run `scripts/break.sh <name>`, find the root cause **without opening the YAML first**, then `scripts/recover.sh <name>`.

| Scenario | First signal | Muscle being trained |
|---|---|---|
| `wrong-image` | Pod not ready; events | `kubectl describe pod` → events/image errors |
| `crashloop` | `CrashLoopBackOff` | `kubectl logs --previous` |
| `bad-probe` | Pod running, zero endpoints | `probes vs ports`, `kubectl get endpoints` |
| `wrong-selector` | Service exists, connection times out | label/selector/EndpointSlice |
| `oom` | restarts climbing | `kubectl top pod`, Last State: OOMKilled |

Diagnosis protocol for everything:
1. `kubectl -n app get pods` — which one looks wrong?
2. `kubectl -n app describe pod <pod>` — events, last state, probe settings.
3. `kubectl -n app logs <pod> [--previous]`.
4. Check the **controller chain**: Deployment → ReplicaSet → Pod.
5. For networking: `kubectl -n app get svc,endpointslice,ep` and match selectors to labels.
6. Only then open the file and fix the root cause.
