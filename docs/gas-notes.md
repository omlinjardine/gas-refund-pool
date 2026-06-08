# Gas accounting notes

Working notes for `GasRefundPool.sol`. Figures are rough local estimates from
solc 0.8.20 with the optimizer disabled; treat them as relative costs, not
benchmarks.

## Storage layout

| Slot | Contents |
| --- | --- |
| 0 | `admin` and `recorder` packed beside `refundBps` |
| 1 | `totalGasRecorded` |
| 2 | `totalRefunded` |
| 3 | `_entered` flag |
| keccak | `_accounts` entries |

## Per-call costs

- `recordGas` writes one warm slot for a returning user, and one cold slot plus
  a list push on first contact.
- `recordGasBatch` amortises the 21k transaction base cost across participants;
  the marginal cost per extra user is dominated by the storage write.
- `refund` performs one storage update, one event and one value transfer. The
  recipient pays no gas beyond the call frame.

## Refund formula

`owed = gasSpent * refundBps / 10_000`, capped by the pool balance at claim
time. The rate is applied to lifetime gas, so changing `refundBps` moves every
outstanding entitlement at once; operators should treat a rate change as a
balance-sheet event.

## Known limits

- Gas units are written by the recorder, so the contract trusts that key
  completely.
- A participant with zero recorded gas cannot call `refund`; the call reverts
  with `NothingRecorded`.
- Rounding always favours the pool by at most one wei per claim.
