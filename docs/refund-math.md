# Refund math

Notes on how `pendingRefund` and `refund` agree.

## Formula

    entitled = gasSpent * refundBps / 10_000
    owed     = entitled - refunded   (clamped at zero)

Integer division truncates toward zero, so the pool keeps the remainder.

## Worked example

| Step | gasSpent | refundBps | refunded | pending |
| --- | --- | --- | --- | --- |
| after record | 250000 | 2000 | 0 | 50000 |
| after claim | 250000 | 2000 | 50000 | 0 |
| rate lowered | 250000 | 1000 | 50000 | 0 |
| more gas | 400000 | 1000 | 50000 | 0 |

Lowering the rate after a claim can leave a participant over-refunded; the
contract clamps at zero rather than clawing value back.

## Invariants

- `totalRefunded` only grows and equals the sum of paid amounts.
- `pendingRefund` can exceed the pool balance, in which case `refund` reverts
  with `RefundExceedsPool` until the pool is topped up.
- A rate change never touches stored balances, only the derived entitlement.
