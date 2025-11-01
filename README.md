# 📜 Legal Contract Repository

A blockchain-based immutable smart contract system for legal agreements including land transfers, marriage contracts, and other legal documents.

## 🌟 Features

- ✅ **Immutable Contract Storage** - Store legal contracts permanently on blockchain
- 🔐 **Multi-Party Signatures** - Support for multiple parties to sign contracts
- 👥 **Party Management** - Track all parties involved in each contract
- 📝 **Contract Types** - Support for various legal document types (land, marriage, etc.)
- 🏛️ **Jurisdiction Support** - Specify legal jurisdiction for contracts
- 👨‍⚖️ **Witness System** - Add witnesses to legal agreements
- 🔄 **Contract Amendments** - Modify contracts before execution
- 📊 **Contract Status Tracking** - Track pending, executed, and revoked contracts

## 🚀 Getting Started

### Prerequisites

- Clarinet CLI installed
- Stacks wallet for testing

### Installation

```bash
clarinet new legal-contracts
cd legal-contracts
```

Copy the contract code to `contracts/legal-contract-repository.clar`

### Testing

```bash
clarinet console
```

## 📖 Usage

### Creating a Contract

```clarity
(contract-call? .legal-contract-repository create-contract 
  "land-transfer" 
  "Property Sale Agreement - 123 Main St" 
  0x1234567890abcdef1234567890abcdef12345678 
  (list 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
  "New York, USA"
  (some u1000000)
  false
)
```

### Signing a Contract

```clarity
(contract-call? .legal-contract-repository sign-contract 
  u1 
  0xabcdef1234567890abcdef1234567890abcdef12
)
```

### Executing a Contract

```clarity
(contract-call? .legal-contract-repository execute-contract u1)
```

### Adding a Witness

```clarity
(contract-call? .legal-contract-repository add-witness 
  u1 
  'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM
)
```

## 🔍 Read-Only Functions

### Get Contract Details

```clarity
(contract-call? .legal-contract-repository get-contract u1)
```

### Check User's Contracts

```clarity
(contract-call? .legal-contract-repository get-user-contracts tx-sender)
```

### Verify Party Status

```clarity
(contract-call? .legal-contract-repository is-party-to-contract u1 tx-sender)
```

## 📋 Contract Types Supported

- 🏠 **Land Transfer** - Property ownership transfers
- 💒 **Marriage** - Marriage agreements and prenups  
- 🤝 **Business** - Partnership and business agreements
- 📄 **General** - Other legal documents

## 🔒 Security Features

- **Access Control** - Only contract parties can sign/interact
- **Status Validation** - Prevents invalid state transitions
- **Creator Privileges** - Contract creators have special permissions
- **Immutable Records** - All contract data permanently stored

## 🛠️ Contract Functions

| Function | Description | Access |
|----------|-------------|---------|
| `create-contract` | Create new legal contract | Anyone |
| `sign-contract` | Sign existing contract | Parties only |
| `execute-contract` | Execute signed contract | Parties only |
| `add-witness` | Add witness to contract | Creator only |
| `revoke-contract` | Revoke pending contract | Creator only |
| `amend-contract` | Modify contract content | Creator only |

## 📊 Data Structures

- **Contracts** - Main contract data with parties and status
- **Signatures** - Digital signatures from each party
- **User Contracts** - Mapping of users to their contracts
- **Metadata** - Additional contract information (jurisdiction, expiry)

## 🤝 Contributing

1. Fork the repository
2. Create feature branch
3. Add tests for new functionality
4. Submit pull request

## 📄 License

MIT License - Feel free to use for legal contract management systems.
```

**Git Commit Message:**
```
feat: implement blockchain legal contract repository MVP with multi-party signatures
```

**GitHub Pull Request Title:**
```
🏗️ Add Legal Contract Repository Smart Contract MVP
```

**GitHub Pull Request Description:**
```
## 📜 Legal Contract Repository MVP

This PR introduces a comprehensive blockchain-based legal contract repository system built with Clarity smart contracts.

### ✨ What's Added

- **Core Contract System** - Complete smart contract for managing legal agreements
- **Multi-Party Support** - Handle contracts with multiple parties and signatures  
- **Contract Lifecycle** - Full workflow from creation to execution
- **Witness System** - Add legal witnesses to contracts
- **Amendment Support** - Modify contracts before execution
- **Access Control** - Secure permissions for different user roles

### 🔧 Technical Implementation

- 150+ lines of clean Clarity code
- Comprehensive error handling with custom error codes
- Efficient data structures using maps for scalability
- Read-only functions for contract querying
- Support for various contract types (land, marriage, business)

### 📚 Documentation

- Complete README with usage examples
- Function reference table
- Security features overview
- Getting started guide with code examples

### 🎯 Use Cases

- Land/property transfer agreements
- Marriage contracts and prenups
- Business partnership agreements  
- General legal document storage

Ready for testing and deployment on Stacks blockchain.
