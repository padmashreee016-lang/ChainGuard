# ChainGuard — AI + IoT + Blockchain Smart Cold-Chain Monitor

## 1. Abstract
Vaccines, medicines and frozen food spoil if their temperature leaves a safe range during transport.
Today the temperature logs are kept by the transporter, so they can be edited, and spoilage is usually
noticed only after delivery. ChainGuard combines three technologies:

- **IoT** — sensor nodes in each truck measure temperature, humidity, door state and GPS every second.
- **AI** — an Isolation Forest model detects abnormal readings and a trend forecast warns *before* the safe limit is crossed.
- **Blockchain** — every reading and AI verdict is stored in a hash-linked ledger, and a smart contract automatically rejects a shipment after 5 temperature breaches. Nobody can secretly change the history.

## 2. How to run
| What | How |
|---|---|
| Main demo | Double-click `index.html` (any modern browser, works offline, nothing to install) |
| Smart contract on real Ethereum VM | Open https://remix.ethereum.org, paste `ColdChain.sol`, compile, deploy (see section 6) |

## 3. Architecture
```
 IoT sensor nodes ──MQTT──> Gateway ──> AI model ──> Smart contract ──> Blockchain
 (temp, humidity,                       (Isolation    (breach count,     (blocks: Merkle root,
  door, GPS)                             Forest +      auto-reject,       SHA-256, proof-of-work,
                                         forecast)     events)            prevHash links)
                                                            │
                                                            └──> Dashboard (live charts, alerts, block explorer)
```

## 4. Modules
| Module | What it does | Where in the code (`index.html`) |
|---|---|---|
| IoT layer | 3 simulated truck sensor nodes with a physical model of a refrigerated container; publishes JSON on MQTT-style topics | `DEVICE_DEFS`, `stepPhysics`, `mqtt` |
| AI layer | Isolation Forest (100 trees) trained on normal data only; linear-regression forecast; spoilage risk score | `IsolationForest`, `trainModel`, `forecast`, `riskOf` |
| Smart contract | Registers shipments, logs readings, counts breaches, flags AI anomalies, auto-rejects | `ColdChainContract` (JS mirror) and `ColdChain.sol` (Solidity) |
| Blockchain | SHA-256, Merkle root, proof-of-work mining, chain validation | `sha256`, `merkleRoot`, `proofOfWork`, `Blockchain` |
| Dashboard | Live charts, AI table, contract events, block explorer, attack simulation | `render`, `renderChain` |

## 5. Demo script (about 5 minutes)
1. **Open `index.html`.** Say: "Three trucks are sending sensor data every second. This is the IoT layer." Point at the MQTT feed at the bottom.
2. **Point at the AI panel.** "The model was trained on normal readings only. Each reading gets an anomaly score; the white marker is the threshold." Read out the accuracy / precision / recall line.
3. **Point at the blockchain strip.** "Every 5 seconds the readings are packed into a block. Each block stores the hash of the previous block." Click a block to show its transactions, nonce and hashes.
4. **Click "Simulate cooling failure" on Vaccine Truck A.**
   - Within about 2–4 seconds the AI flags an anomaly and the shipment becomes **AT RISK**.
   - A few seconds later the temperature crosses 8°C. The AI insights log shows "EARLY WARNING: AI flagged ... N s before the first breach".
   - After 5 breaches the smart contract emits `ShipmentRejected` and the status becomes **REJECTED** — automatically, with no human involved.
5. **Click "Open door" on another truck.** Humidity spikes, the AI flags it, and it recovers (status returns to IN TRANSIT).
6. **Click "Tamper with a reading".** "Suppose the transporter edits the log to hide the breach." The block turns red and the header shows TAMPERING DETECTED. The edited row is highlighted.
7. **Click "Attacker re-mines block".** "Even if the attacker redoes the proof-of-work for that block, the next block still points to the old hash, so the chain is broken."
8. **Click "Undo tampering"** then **"Validate chain"** to show it is valid again.
9. (Optional) Show `ColdChain.sol` running in Remix.

## 6. Running the Solidity contract in Remix (optional, 2 minutes, needs internet)
1. Go to https://remix.ethereum.org, create `ColdChain.sol`, paste the code.
2. "Solidity compiler" tab → Compile. "Deploy & run" tab → Environment "Remix VM" → Deploy.
3. Call, in order (temperatures are in tenths of a degree):
   - `registerShipment` with `"TRK-A","Vaccines",20,80`
   - `logReading` with `"TRK-A",52,45,430,0x0000000000000000000000000000000000000000000000000000000000000000` (normal, 5.2°C)
   - `logReading` with `"TRK-A",95,45,720,0x0000000000000000000000000000000000000000000000000000000000000000` — call this **5 times**
   - `getStatus` with `"TRK-A"` → returns status `2` (REJECTED), violations `5`
4. Open the transaction logs to show the `TemperatureBreach` and `ShipmentRejected` events.

## 7. Algorithms used
- **Isolation Forest** — builds random trees that split the data; unusual points get isolated in fewer splits, so a short average path length means an anomaly. Score = 2^(−E[h(x)] / c(n)). It is unsupervised, so it needs only normal data — good because real faults are rare.
- **Features** — temperature difference from setpoint, humidity difference from normal, rate of temperature change. The rate feature is what gives the early warning.
- **Linear regression forecast** — fits a line through the last 10 readings and predicts 15 s ahead; estimates the time left until the limit is crossed.
- **SHA-256** — hash function; any change in input gives a completely different 256-bit output.
- **Merkle root** — pairwise hashing of all transaction hashes into a single root stored in the block header.
- **Proof-of-work** — find a nonce so the block hash starts with `000` (difficulty 3).
- **Smart contract** — code on the blockchain that enforces rules automatically.

## 8. Results
Fill these in from the AI panel on your screen (they vary slightly each run because training is random):
accuracy ___ %, precision ___ %, recall ___ %, F1 ___ %, AI early-warning lead time ___ s, average mining time ___ ms.

## 9. Limitations and future scope
- Sensors are simulated in software; the next step is a real ESP32 + DHT22 publishing to a Mosquitto MQTT broker.
- The demo ledger runs on a single node inside the browser; the next step is deploying `ColdChain.sol` to an Ethereum testnet (Sepolia) or Hyperledger Fabric with multiple nodes.
- Storing every reading on a public chain is expensive; in production only the hash of each batch goes on-chain and raw data goes to IPFS or a database.
- The model could be upgraded to an LSTM for longer-range spoilage prediction.

## 10. Likely viva questions
**Why blockchain instead of a normal database?** The transporter, manufacturer and buyer don't trust each other. A database has one admin who can edit records; a blockchain is shared and tamper-evident.

**How is tampering detected?** Changing a reading changes its transaction hash, which changes the Merkle root, which no longer matches the block hash. Fixing that block's hash breaks the next block's `prevHash`.

**Why Isolation Forest?** It is unsupervised, fast, needs little memory (could run on an edge gateway) and does not need labelled fault data.

**Where exactly is the IoT part?** The sensor nodes and the MQTT publish/subscribe messaging. Here they are simulated with a physical model; the same JSON payload would come from an ESP32.

**What does the smart contract do?** It registers shipments with a safe range, records readings, counts breaches, changes status to AT_RISK on an AI alert and REJECTED after 5 breaches, and emits events.

**What is the nonce?** The number miners change repeatedly until the block hash meets the difficulty target.

**What is a 51% attack?** If one party controls most of the mining power it can rewrite blocks faster than everyone else. That is what the "Attacker re-mines block" button illustrates.

**Is the AI on-chain?** No. The AI runs off-chain at the gateway (computation on-chain is costly); only its verdict and score are written on-chain.

**What consensus is used?** Proof-of-work in the demo. A real deployment would use proof-of-stake (Ethereum) or a permissioned consensus such as Raft/PBFT (Hyperledger).

**What is gas?** The fee paid for executing contract functions on Ethereum; it is why only hashes, not raw data, should be stored on-chain.
