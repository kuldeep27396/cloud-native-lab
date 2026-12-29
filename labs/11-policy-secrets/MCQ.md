# 11 · Policy and secrets — MCQs

[Course](../README.md) / [Module overview](README.md) / **2 of 3 · MCQs**

Choose one answer per question. Expand the explanation after you decide. Give yourself one point for each correct first attempt.

## 1. RBAC permits a developer to create Pods, yet a policy rejects the submitted Pod. Why?

- **A.** Admission checks the proposed object after authorization
- **B.** The scheduler denied the image after startup
- **C.** The container failed its health check
- **D.** RBAC automatically disables admission

<details>
<summary>Check answer 1</summary>

**A.** Permission to submit a request and acceptance of its contents are separate decisions. A denied create request does not persist the Pod.

</details>

## 2. Why can a validating webhook inspect a field injected by a mutating webhook?

- **A.** It always runs before mutation
- **B.** Validation runs after the mutation phase
- **C.** It reads the running container
- **D.** Both webhooks must be installed by the same team

<details>
<summary>Check answer 2</summary>

**B.** Mutating admission may add fields. Validating admission then checks the resulting object before persistence.

</details>

## 3. Which Gatekeeper resource supplies reusable policy logic and defines a new constraint type?

- **A.** A RoleBinding
- **B.** An ExternalSecret
- **C.** A ConstraintTemplate
- **D.** A SecretStore

<details>
<summary>Check answer 3</summary>

**C.** The template defines the policy and its parameters. A constraint instance selects the resources and supplies the settings for that policy.

</details>

## 4. Why should a base64-encoded Kubernetes Secret manifest stay out of a public Git repository?

- **A.** Kubernetes automatically rotates the value on every push
- **B.** Base64 prevents the API server from reading it
- **C.** Git cannot store base64
- **D.** Anyone who can read it can decode the value

<details>
<summary>Check answer 4</summary>

**D.** Base64 is reversible encoding. Keep sensitive values in a protected store and commit only safe references.

</details>

## 5. The provider connection is already configured. Which ESO object maps a remote key into a target Kubernetes Secret and specifies its refresh interval?

- **A.** Constraint
- **B.** ServiceAccount
- **C.** Deployment
- **D.** ExternalSecret

<details>
<summary>Check answer 5</summary>

**D.** The store describes how to reach the provider. The ExternalSecret declares the selected data, destination and refresh settings.

</details>

---

**Score: ___ / 5** · [← Review theory](THEORY.md) · **[Next: 3 · Practical →](PRACTICAL.md)**
