# gas-refund-pool

A single-file Solidity contract that records gas spent per participant and pays refunds from a funded pool at an admin-set basis-point rate.

Recording is restricted to an admin-appointed recorder. Refunds are pull-based, capped by the current pool balance, and guarded against reentrancy.

Compile and dump the ABI:

    python3 scripts/compile.py GasRefundPool.sol

Requires solc 0.8.20 or newer; the contract has no imports.
