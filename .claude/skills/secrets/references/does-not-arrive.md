# The secret does not arrive, or has the wrong value

For External Secrets with OpenBao. Read the state first; nothing here needs the value on a screen.

Contents: [Where does it stop?](#where-does-it-stop) · [Is the value right?](#is-the-value-right) · [Changing a
manifest that has a value](#changing-a-manifest-that-has-a-value) · [A key that renews
itself](#a-key-that-renews-itself)

## Where does it stop?

| You see | It means | Do |
| --- | --- | --- |
| `refreshTime` is empty on the `ExternalSecret` | It has never synced; it is not "still busy" | Read its condition: a missing path, a missing grant or a missing key |
| One missing key in the error | It stops at the first key that fails, so the keys after it were never tried | Check every key in the list before you ask a person to store one |
| `403` from the vault for one namespace | That namespace has no grant for the path | Generate the grants again and commit them with the manifest |
| Two namespaces read one path | The value is shared, so a leak in one is a leak in both | Two consumers, two paths |
| A new `PushSecret` with several keys, and the vault holds one | The first run can land part of them | Sync once more, and check the consumer instead of `Synced` |
| `secret not managed by external-secrets` | A person wrote that path, and a `PushSecret` does not overwrite it | Store the generated value under another path, then point everyone who reads it there |
| The Secret is right and the app still uses the old value | It read it at start | Restart it, or let the reloader do that |

A person can sync now instead of waiting: `kubectl -n <namespace> annotate externalsecret <name> force-sync="$(date
+%s)" --overwrite`.

## Is the value right?

Print facts about it, never the value: the length, whether it is empty, only digits, starts or ends with a quote or a
line break, holds a colon.

```bash
kubectl -n <namespace> get secret <name> -o jsonpath='{.data.<KEY>}' | base64 -d \
  | python3 -c 'import sys; v=sys.stdin.read(); print(len(v), "digits" if v.lstrip("-").isdigit() else "text", "quoted" if v[:1] in "\"\x27" else "", "ends in newline" if v.endswith("\n") else "")'
```

Two values swapped, a value with its quotes, and an empty one from a prompt that read nothing are the usual three. A
script that stores a value refuses an empty one before it writes.

## Changing a manifest that has a value

- **A generator runs again when its manifest changes** under `refreshPolicy: OnChange`, a label or annotation
  included. Say something about it in the documentation, not in an annotation.
- **A new key in a manifest that generates once** (`refreshInterval: "0"`) does not appear: the Secret counts as done.
  It is made again only when the Secret is deleted, and then every value in it is new. Do that before the app has
  stored anything, or give the new key a manifest of its own.
- **Turning a stored value into a generated one under the same name** can push the old value first. Check after the
  next sync.
- **A `PushSecret` lists each key.** Reading them all back is one line (`dataFrom.extract`).

## A key that renews itself

Only when the old key keeps working next to the new one. The order is: the side that checks the key learns the new
one, then the app gets it, then the old one ends. The other way round is an outage at every renewal.

- The job that renews holds a right that a leaked copy of the job has too. Compare that with what the key itself can
  do.
- Watch the date the issuer reports, not the date you planned.
- Best is no key: a workload that signs in with its own identity has nothing to renew.
