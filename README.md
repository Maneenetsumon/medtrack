
## Overview

MedTrack is a Clarity smart contract that ensures drug authenticity, provenance, and regulatory compliance throughout the pharmaceutical supply chain. The system provides end-to-end tracking, quality verification, and anti-counterfeiting measures for pharmaceutical products.

## Key Features

### 🔐 **Role-Based Access Control**
- **Manufacturers**: Register drugs, create batches, generate verification codes
- **Distributors**: Receive and ship drug batches to pharmacies
- **Pharmacies**: Receive final drug batches for patient dispensing
- **Regulators**: Oversight, quality verification, and recall authority

### 📦 **Drug Registry & Batch Management**
- Register approved pharmaceuticals with NDC numbers
- Create production batches with expiry tracking
- Track quantity movements throughout supply chain
- Automatic expiry date calculation and validation

### 🔍 **Supply Chain Tracking**
- Complete audit trail for each drug batch
- Temperature monitoring for cold chain compliance
- Stage-based progression tracking
- Immutable event logging with timestamps

### 🛡️ **Anti-Counterfeiting**
- Unique verification codes for authenticity
- Batch recall capabilities for safety
- Quality verification by authorized entities
- Tamper-proof tracking records

### 📊 **Compliance & Reporting**
- Regulatory oversight functions
- Participant license tracking
- Contract statistics and analytics
- Comprehensive event history

## Contract Architecture

### Data Structures

#### Participants
```clarity
{
  role: uint,              // 0=Manufacturer, 1=Distributor, 2=Pharmacy, 3=Regulator
  name: string-ascii(100),
  license-number: string-ascii(50),
  is-active: bool,
  registered-at: uint
}
```

#### Drug Registry
```clarity
{
  name: string-ascii(100),
  manufacturer: principal,
  ndc-number: string-ascii(20),    // National Drug Code
  dosage-form: string-ascii(50),
  strength: string-ascii(30),
  approved-date: uint,
  expiry-months: uint,             // Shelf life in months
  is-active: bool
}
```

#### Drug Batches
```clarity
{
  drug-id: uint,
  batch-number: string-ascii(30),
  manufacturer: principal,
  manufacture-date: uint,
  expiry-date: uint,
  quantity-produced: uint,
  quantity-remaining: uint,
  current-stage: uint,             // 0-6 supply chain stages
  current-holder: principal,
  is-recalled: bool,
  quality-verified: bool
}
```

### Supply Chain Stages

| Stage | Code | Description |
|-------|------|-------------|
| Manufactured | 0 | Initial production complete |
| Quality Tested | 1 | QC verification passed |
| Shipped to Distributor | 2 | In transit to distributor |
| Received by Distributor | 3 | At distributor facility |
| Shipped to Pharmacy | 4 | In transit to pharmacy |
| Received by Pharmacy | 5 | At pharmacy for dispensing |
| Dispensed | 6 | Given to patient |

## Core Functions

### Participant Management
- `register-participant` - Register supply chain participants (owner only)
- `deactivate-participant` - Deactivate participants (owner only)

### Drug Registration
- `register-drug` - Register new pharmaceutical products (manufacturers)

### Batch Operations
- `create-batch` - Create new production batch (manufacturers)
- `transfer-batch` - Move batch to next stage (authorized holders)
- `verify-quality` - Mark batch as quality verified (manufacturers/regulators)
- `recall-batch` - Issue batch recall (manufacturers/regulators)

### Verification System
- `generate-verification-code` - Create authenticity codes (manufacturers)
- `verify-authenticity` - Verify product authenticity (anyone)

### Read-Only Functions
- `get-participant` - Retrieve participant information
- `get-drug` - Get drug registry details
- `get-batch` - Get batch information and status
- `get-supply-chain-event` - View supply chain events
- `is-batch-expired` - Check expiry status
- `get-contract-stats` - System statistics

## Getting Started

### Prerequisites
- [Clarinet CLI](https://github.com/hirosystems/clarinet) installed
- Stacks wallet for testing

### Installation

```bash
# Clone the project
cd medtrack

# Check contract syntax
clarinet check

# Run tests
npm install
npm test
```

### Basic Usage

1. **Deploy Contract** (as regulatory authority)
2. **Register Participants**
   ```clarity
   (contract-call? .drug-supply-chain register-participant 'SP1... u0 "PharmaCorp" "MFG-12345")
   ```

3. **Register Drug**
   ```clarity
   (contract-call? .drug-supply-chain register-drug "Aspirin 325mg" "12345-678-90" "Tablet" "325mg" u24)
   ```

4. **Create Batch**
   ```clarity
   (contract-call? .drug-supply-chain create-batch u1 "BATCH-001" u1000 none)
   ```

5. **Transfer Batch**
   ```clarity
   (contract-call? .drug-supply-chain transfer-batch u1 'SP2... u2 u500 none "Shipped to distributor")
   ```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Insufficient permissions |
| u101 | ERR-DRUG-NOT-FOUND | Drug not in registry |
| u102 | ERR-BATCH-NOT-FOUND | Batch does not exist |
| u103 | ERR-INVALID-STAGE | Invalid supply chain stage |
| u104 | ERR-ALREADY-EXISTS | Resource already exists |
| u105 | ERR-EXPIRED | Drug batch has expired |
| u106 | ERR-INVALID-QUANTITY | Invalid quantity specified |
| u107 | ERR-TRANSFER-FAILED | Transfer operation failed |
| u108 | ERR-VERIFICATION-FAILED | Authenticity verification failed |
| u109 | ERR-INVALID-PARTICIPANT | Participant not registered/active |

## Security Features

- **Role-based permissions** prevent unauthorized operations
- **Expiry validation** ensures expired drugs cannot be transferred
- **Recall system** enables immediate safety responses
- **Immutable audit trail** provides complete transparency
- **Temperature tracking** ensures cold chain compliance
- **Quality verification** requires authorized approval

## Use Cases

### 1. Drug Authentication
Patients and healthcare providers can verify drug authenticity using verification codes, ensuring they receive genuine pharmaceuticals.

### 2. Supply Chain Transparency
Complete visibility into drug movement from production to patient, enabling rapid response to quality issues.

### 3. Regulatory Compliance
Automated compliance checking and reporting for regulatory authorities and audits.

### 4. Recall Management
Efficient batch recalls with precise tracking of affected products and their locations.

### 5. Quality Assurance
Built-in quality checkpoints and verification requirements throughout the supply chain.

## Development

### Testing
```bash
# Run all tests
npm test

# Check contract syntax
clarinet check

# Console testing
clarinet console
```

### Project Structure
```
medtrack/
├── contracts/
│   └── drug-supply-chain.clar
├── tests/
│   └── drug-supply-chain.test.ts
├── settings/
│   ├── Devnet.toml
│   ├── Mainnet.toml
│   └── Testnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Implement changes with tests
4. Run `clarinet check` to validate
5. Submit pull request

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Contact

For questions, issues, or contributions, please create an issue in the project repository.

---

**Built with ❤️ using Clarinet and the Stacks blockchain**