# Creator Identity and Account Erasure

## Purpose

How creators are identified in recipes without exposing who they are, and what happens to attribution when an account
is deleted. Decision: [ADR-0021](../decisions/ADR-0021-pseudonymous-creator-identity.md).

## Model

```mermaid
flowchart LR
  subgraph Private["Halo Backend Identity Service (private)"]
    Acc["Halo account<br/>(Matrix id, email, credentials)"]
    Map["account ↔ Creator ID mapping"]
  end
  subgraph Public["Creator Directory (public; Identity Service)"]
    Prof["Creator ID → public profile<br/>(chosen creator name, status)"]
    Keys["Creator ID → public keys (M5)"]
  end
  R["Recipe meta.author / lineage<br/>{kind: creator, id: cr_…}"]
  Acc --- Map --- Prof
  Prof --- Keys
  R -->|resolves name via| Prof
```

- **Creator ID:** `cr_` + 26 lowercase base32 characters, generated at random when a user first shares or saves a
  creation. It is not derived from any account data, so it cannot be reversed into one.
- **Recipes carry only the Creator ID.** Never an email address, Matrix id, phone number, credential, real name or other
  direct identifier (schema pattern and rule S16 reject `@`, `:` and phone-like values). Display names are not stored
  in recipes; clients resolve them from the creator directory and cache them.
- **Separation:** the public creator profile (a chosen creator name) is separate from the Halo account profile. The
  mapping between account and Creator ID exists only in Halo's backend and is never published.
- **Pseudonymous is still personal data.** A Creator ID can be linked to a person by Halo and possibly by context. It is
  not treated as exempt from privacy obligations: access, export and erasure requests cover it.

## Attribution states

| State | Recipe content | Displayed |
|---|---|---|
| Active | `{kind: "creator", id}` | The creator name from the directory |
| Deleted creator | Unchanged `{kind: "creator", id}`; directory status `deleted` | "Deleted creator" |
| Anonymous | `{kind: "anonymous"}` (no id) | "Anonymous creator" |
| Built-in | `{kind: "builtin", id: "halo"}` | "Halo" |

## Account deletion *(proposed; pending Halo Privacy Policy approval)*

1. Halo deletes the account and the account ↔ Creator ID mapping.
2. The directory marks the Creator ID `deleted`, removes the public profile (name, avatar) and revokes its keys.
3. Clients stop showing the name and show "Deleted creator" when they next refresh the directory.
4. **Preferred** ([ADR-0024](../decisions/ADR-0024-identity-and-safety-operations.md)): saved copies are **anonymised where legally
   permitted**. Halo clients rewrite the deleted creator's entries to `{kind: "anonymous"}`. This changes those
   recipes' content hashes and makes that creator's signatures unverifiable; lineage structure, ancestor hashes and
   other creators' attribution are kept.
5. **Fallback:** keep the pseudonymous Creator ID only where anonymisation is not permitted or not required, and only
   as Halo's approved Privacy Policy and applicable law allow.

Both options are **pending Halo Privacy Policy approval** and must not be implemented before it is approved.

## Status

Schema (Creator ID, anonymous state) and validation (S16) **implemented**. Creator Directory (run by the Halo Backend Identity
Service), mapping, deletion flow and anonymisation **specified** (M5); deletion behaviour pending policy approval.
