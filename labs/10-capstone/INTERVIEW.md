# 10 — Capstone: interview questions

**Q: What order do you investigate a 5xx alert firing after a canary?**
Dashboards first (which path, which version, from when), then pods (which ones,
are they Ready), then logs on only those pods, then differentiate "app is
broken" from "traffic is misrouted." The drill grades this order because
any other order wastes minutes before narrowing blast radius.

Follow-ups: what's the risk of going straight to logs?

**Q: "Mitigate then fix" — why the order?**
Restoring service ends the customer-visible incident; fixing the cause may
take hours of code review. The etiquette is: rollback first (weight change,
rollback), then root-cause calmly. The mistake is confusing "pods restarted"
with "service recovered," and "service recovered" with "we fixed it."

Follow-ups: which command is the mitigation lever in this repo for a bad
canary?

**Q: What's the difference between an alert and a signal?**
An alert is a rule that fires on a metric (`HighHttp5xxRate`); a signal is
evidence in dashboards/logs/traces. You chase the signal to understand; the
alert starts the clock. The alert tells you *what*, the signal tells you *why*.

Follow-ups: which Prometheus view showed you the alert's input query?

**Q: When do you roll back a canary vs push a hotfix?**
Roll back when the blast radius exceeds your error budget or the fix isn't
imminent; roll forward when the fix is a one-line change you're confident in.
The default should be roll back — your diffs get smaller and your postmortems
shorter.

Follow-ups: what's the decision rule in your company's current runbook?

**Q: What's missing if you fix the root cause by editing the live Deployment?**
Everything after today. GitOps `selfHeal` will undo it in ~3 minutes; Helm
will on the next upgrade; someone will `kubectl rollout restart` it away. "Fix
in cluster" is temporary; "fix in Git" is durable. That's the discipline module
06 was secretly training.

Follow-ups: which repo object in this course would overwrite your manual fix?

**Q: How do you distinguish "traffic is misrouted" from "app is broken"?**
Traffic faults affect *which* version or endpoint gets hit and show pathology
proportional to the canary weight — here, ~10% of calls fail. App faults break
every pod carrying the bad config, independent of weight. Look at per-version
error rates to see which side of the line you're on.

Follow-ups: which Grafana panel proves that discrimination in a minute?

**Q: What should be in an incident report's contributing factors section?**
Everything that made the incident possible or its detection slow — not just
the trigger. In this drill: the flag didn't get caught in CI, no canary
analysis gate, and the alert only fires on >5% overall rather than per-version.
Skipping this section turns postmortems into "we fixed the flag" instead of
"we fixed the conditions."

Follow-ups: which of those is a code change and which is process?

**Q: How do you prevent "the v2 flag made it to prod" in the future?**
CI that rejects `LAB_*` env vars in production manifests, a canary analysis
step that holds promotion if the error rate rises on 10% traffic, and a
runbook that makes `make istio-reset` the default first response. Tools over
reminders.

Follow-ups: which stage in `.github/workflows/ci.yaml` would host that check?

**Q: Why does the seeded flag produce 503s only on summary calls?**
`LAB_INFERENCE_FAIL` short-circuits the LLM path in `app/main.py` — everything
else on v2 (health, reads, writes) still works. That's a very realistic class
of partial outage: one feature broken, the rest green, aggregate 5xx low
enough to miss without per-path alerting.

Follow-ups: which of the five alert rules in this repo would have caught the
same defect if it had been an inference error instead of a flag?

**Q: What does "no reading the YAML first" actually train?**
Symptom-first debugging: most real incidents give you no file to blame. The
failures/README.md six-step protocol — pod list, describe, logs (current and
previous), controller chain, endpoints/selectors, then the file — is a general
muscle, not just a lab ritual.

Follow-ups: which step catches `wrong-selector` instantly?

**Q: How do you know when the incident is *over*?**
When the alert has been inactive for two evaluation windows and the temporary
mitigation has been replaced by a permanent fix in git. "Pods are green" is
necessary but not sufficient — the traffic weights, the flags, and the git
source all need to say the same thing.

Follow-ups: which command in this repo proves the last one?

**Q: What's a blameless postmortem, concretely?**
You name systems, not people: "the canary promoted a release carrying a lab
flag because CI has no check for it," not "Kuldeep shipped a broken release."
Blameless isn't politeness; it's the only way contributing factors get admitted
instead of hidden.

Follow-ups: what's the anti-pattern sentence that signals a blaming
postmortem?

**Q: Which six things must an on-call runbook entry always contain?**
The alert name, the first three commands, the expected healthy output, the
mitigation lever, the escalation path, and the "over when" criteria. This
capstone walks through writing one; most production runbooks are missing at
least two.

Follow-ups: which one does this drill's `make istio-reset` answer?
