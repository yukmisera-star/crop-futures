# Crop Futures 🌾

A decentralized crop futures trading platform for smallholder farmers to hedge against price volatility and secure predictable income from their harvests.

## Overview

The Crop Futures system provides smallholder farmers with tools to:
- Create futures contracts for their expected harvests
- Lock in prices before harvest time
- Reduce exposure to market price volatility
- Access upfront capital for farming operations

## System Architecture

The platform consists of two main smart contracts:

### 1. **Futures Manager Contract**
- Creates and manages crop futures contracts
- Handles contract specifications (crop type, quantity, delivery date, price)
- Manages contract lifecycle from creation to settlement
- Provides price discovery and matching mechanisms

### 2. **Settlement Contract** 
- Handles contract settlement and payment processing
- Manages collateral deposits and releases
- Processes delivery confirmations
- Handles dispute resolution mechanisms

## Key Features

### For Farmers (Contract Creators)
- **Price Protection**: Lock in prices before harvest to avoid market downturns
- **Cash Flow**: Access to upfront payments for operational expenses
- **Risk Management**: Hedge against weather, market, and operational risks
- **Market Access**: Connect directly with buyers without intermediaries

### For Buyers (Contract Purchasers)
- **Supply Security**: Guaranteed crop delivery at agreed prices
- **Price Predictability**: Fixed pricing for budget planning
- **Quality Assurance**: Standardized contract terms and quality metrics
- **Direct Sourcing**: Connect directly with farmers

## Contract Lifecycle

1. **Contract Creation**: Farmer creates futures contract with crop details
2. **Market Listing**: Contract becomes available for buyers
3. **Matching**: Buyers can purchase available contracts
4. **Collateral Deposit**: Both parties deposit required collateral
5. **Farming Period**: Farmer grows the crop during contract term
6. **Delivery**: Farmer delivers crop as per contract specifications
7. **Settlement**: Payment released and contract completed

## Supported Crop Types

- Grains (wheat, corn, rice, barley)
- Legumes (soybeans, chickpeas, lentils)
- Cash crops (coffee, cocoa, cotton)
- Vegetables (tomatoes, onions, potatoes)

## Risk Management

- **Collateral Requirements**: Both parties deposit collateral
- **Quality Standards**: Defined quality metrics for each crop type
- **Delivery Verification**: Multi-party verification system
- **Insurance Integration**: Optional crop insurance for additional protection

## Benefits

### Economic Impact
- Reduced price volatility exposure for farmers
- Improved access to capital for farming operations
- Enhanced supply chain predictability for buyers
- Reduced intermediary costs

### Social Impact
- Empowers smallholder farmers with financial tools
- Promotes sustainable farming practices
- Strengthens rural economies
- Improves food security through reliable supply chains

## Technology Stack

- **Smart Contracts**: Built on Stacks blockchain using Clarity
- **Consensus**: Proof of Transfer (PoX) for security
- **Settlement**: STX tokens for payments and collateral
- **Governance**: Decentralized parameter management

## Getting Started

### Prerequisites
- Clarinet CLI for development
- Stacks wallet for transactions
- Node.js for testing framework

### Installation
```bash
git clone <repository-url>
cd crop-futures
npm install
```

### Testing
```bash
npm test
clarinet check
```

### Deployment
Deploy contracts to Stacks blockchain using Clarinet deployment tools.

## Contract Parameters

### Futures Manager
- Minimum contract duration: 30 days
- Maximum contract duration: 365 days
- Supported crop types: 20+ varieties
- Minimum quantity: 100 kg
- Maximum quantity: 10,000 kg per contract

### Settlement
- Collateral requirement: 10-20% of contract value
- Settlement window: 7 days after delivery date
- Quality dispute period: 3 days
- Penalty rates: 1-5% for non-compliance

## Use Cases

### Small-scale Farmer
Maria grows 5 hectares of corn and wants to secure a price of $200/tonne before planting. She creates a futures contract for 15 tonnes, receives upfront payment, and has guaranteed income regardless of market fluctuations.

### Agricultural Processor
A grain processing company needs steady corn supply. They purchase futures contracts from multiple farmers, ensuring consistent raw material flow at predictable prices for their operations.

### Cooperative Farming
A farmers' cooperative creates bulk futures contracts, pooling resources to access better prices and sharing risks across multiple members.

## Roadmap

- **Phase 1**: Core futures and settlement contracts
- **Phase 2**: Mobile app for farmer accessibility
- **Phase 3**: Integration with weather data oracles
- **Phase 4**: Cross-border trading capabilities
- **Phase 5**: Carbon credit integration for sustainable farming

## Contributing

Contributions are welcome! Please ensure all contracts pass `clarinet check` and include comprehensive tests for new features.

## License

This project is open source and available under the MIT License.
