

# 🌾 STX Yield Farming Protocol

A decentralized yield farming protocol built on the **Stacks blockchain**, enabling users to **stake STX tokens** and earn **on-chain rewards**.

This protocol supports **multiple farming pools**, automatic reward calculations, secure staking and unstaking, and transparent reward distribution with optimized contract logic.

---

## 🚀 Features

* **Pool Creation** – Admin can create multiple farming pools with customizable reward rates and durations.
* **STX Staking** – Users can securely stake STX tokens in active pools.
* **Unstaking** – Users can unstake partially or fully at any time (if the pool is active).
* **Reward Distribution** – Rewards accumulate per block and are claimable by users.
* **Fair Reward Calculation** – Rewards are calculated per staked token using accumulated reward metrics.
* **Pool Management** – Admin can deactivate pools when needed.
* **Transparency** – On-chain read-only queries for pool info, user stakes, and pending rewards.

---

## 📦 Contract Overview

### **Data Structures**

* **`farming-pools`** → Stores pool configurations (name, reward rate, total staked, active status, start & end blocks).
* **`user-stakes`** → Tracks user stakes, reward debts, and last claim block.
* **`pool-rewards`** → Tracks pool-level reward accumulation and distributions.

### **Error Codes**

* `ERR_UNAUTHORIZED (u200)` → Unauthorized caller.
* `ERR_INSUFFICIENT_BALANCE (u201)` → Not enough balance or stake.
* `ERR_POOL_NOT_FOUND (u202)` → Invalid pool ID.
* `ERR_INVALID_AMOUNT (u203)` → Stake/unstake amount must be > 0.
* `ERR_NO_REWARDS (u204)` → No pending rewards to claim.
* `ERR_POOL_INACTIVE (u205)` → Pool is inactive or ended.
* `ERR_INVALID_INPUT (u206)` → Invalid input parameters.

---

## ⚙️ Functions

### 🔹 **Public Functions**

* **`(create-pool name reward-rate duration)`** → Admin creates a new farming pool.
* **`(stake pool-id amount)`** → Stake STX tokens in a pool.
* **`(unstake pool-id amount)`** → Unstake tokens and optionally claim rewards.
* **`(claim-rewards pool-id)`** → Claim accumulated rewards without unstaking.
* **`(deactivate-pool pool-id)`** → Admin can deactivate a pool.

### 🔹 **Private Functions**

* **`(update-pool-rewards pool-id)`** → Updates pool reward calculations.
* **`(calculate-pending-rewards user pool-id)`** → Computes pending user rewards.

### 🔹 **Read-Only Functions**

* **`(get-pool-info pool-id)`** → Fetch details of a farming pool.
* **`(get-user-stake user pool-id)`** → Fetch a user’s stake details.
* **`(get-pending-rewards user pool-id)`** → Get pending rewards for a user.
* **`(get-pool-rewards pool-id)`** → Fetch reward statistics of a pool.

---

## 🛠️ Example Workflow

1. **Admin** creates a pool:

   ```clarity
   (create-pool "STX Farming Pool" u50 u10000)
   ```

   * Name: `"STX Farming Pool"`
   * Reward rate: `50 STX per block`
   * Duration: `10,000 blocks`

2. **User** stakes tokens:

   ```clarity
   (stake u1 u1000) ;; Stake 1000 STX in pool 1
   ```

3. **User** claims rewards:

   ```clarity
   (claim-rewards u1)
   ```

4. **User** unstakes tokens:

   ```clarity
   (unstake u1 u500) ;; Withdraw 500 STX from pool 1
   ```

---

## 🔐 Security Considerations

* **Owner-only actions** – Only the contract owner can create or deactivate pools.
* **Checks & balances** – Validation on input values, pool existence, and balances.
* **Overflow protection** – Reward calculations use scaled math (`u1000000`) to prevent precision loss.
* **Safe transfers** – Uses `stx-transfer?` within contract context for secure fund handling.

---

## 📊 Future Improvements

* Support for **custom reward tokens (SIP-010 fungible tokens)** instead of raw STX.
* Enhanced **multi-pool reward strategies** (e.g., weighted APR).
* Governance-controlled pool creation & reward distribution.
* Advanced analytics for pool performance tracking.

