# Deployment checklist

Steps for putting `GasRefundPool` on a network.

1. Compile with `python3 scripts/compile.py GasRefundPool.sol` and confirm the
   ABI lists `recordGas`, `recordGasBatch`, `refund` and `pendingRefund`.
2. Deploy with an admin address that is a multisig, and a starting rate at or
   below 6000 bps.
3. Fund the pool with `fundPool()` or a plain transfer; both emit `PoolFunded`.
4. Point the recorder at the backend signer with `setRecorder`.
5. Record one small batch and read `accountOf` to confirm the write.
6. Claim from a test participant and check that `poolSnapshot` totals move by
   the same amount.
7. Keep the admin key offline; the recorder key only needs write access.

## Rollback

There is no pause switch. If the recorder key leaks, rotate it with
`setRecorder`; if the rate is wrong, reset it with `setRefundBps`. Funds already
paid out cannot be recalled.
