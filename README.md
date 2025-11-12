# Rooftop Solar Performance Surety

A blockchain-based surety bond system that releases funds upon verified solar array performance over time.

## Overview

This smart contract system enables transparent and automated surety bond management for rooftop solar installations. The surety bond is released when the solar array achieves verified performance ratio (PR) thresholds over consecutive monitoring periods.

## System Architecture

The system consists of three interconnected smart contracts:

### 1. Irradiance Oracle
Provides satellite-based Global Horizontal Irradiance (GHI) data for expected yield modeling. This contract:
- Stores irradiance measurements from trusted data sources
- Enables querying of historical irradiance data by location and time
- Validates data submissions from authorized oracle operators
- Calculates expected energy production based on irradiance levels

### 2. Performance Ratio Calculator
Calculates the actual performance ratio with environmental adjustments:
- Computes PR as: `(Actual Energy Output) / (Expected Energy Output)`
- Applies temperature coefficients to adjust for thermal losses
- Accounts for soiling and degradation factors
- Stores historical performance data for trend analysis
- Validates performance measurements against expected ranges

### 3. Surety Release Manager
Manages the bond release schedule based on verified performance:
- Holds surety bond funds in escrow
- Monitors consecutive months of PR threshold achievement
- Releases bond funds incrementally when conditions are met
- Provides emergency override capabilities for dispute resolution
- Tracks bond status and release history

## Performance Ratio Calculation

The performance ratio is calculated as:

```
PR = (Actual Energy Output / Expected Energy Output) × 100%
```

Where:
- **Actual Energy Output**: Measured kWh production from the solar array
- **Expected Energy Output**: Theoretical production based on irradiance data, adjusted for:
  - Temperature effects (typically -0.4% to -0.5% per °C above 25°C)
  - Soiling losses (dust, dirt, snow)
  - System degradation over time

A well-performing system typically achieves PR ≥ 75-85%.

## Bond Release Mechanism

The surety bond is released according to the following schedule:

1. **Initial Deposit**: Bond holder deposits surety amount
2. **Performance Monitoring**: System tracks PR monthly
3. **Threshold Verification**: PR must meet or exceed threshold (e.g., 80%)
4. **Consecutive Period**: Threshold must be met for N consecutive months (e.g., 6 months)
5. **Automatic Release**: Bond funds released incrementally upon verification
6. **Complete Release**: Full bond returned after all conditions satisfied

## Key Features

- **Transparent**: All performance data and calculations recorded on-chain
- **Automated**: Bond release triggered automatically when conditions met
- **Verifiable**: Historical data provides audit trail
- **Adjustable**: Configurable thresholds and release schedules
- **Secure**: Funds held in smart contract escrow

## Use Cases

- **Solar Installation Warranties**: Installers post bonds guaranteeing system performance
- **Performance Insurance**: Third parties provide surety bonds for underperforming systems
- **Equipment Warranties**: Manufacturers guarantee panel/inverter performance over time
- **Project Financing**: Lenders require performance bonds to secure loans

## Data Sources

The system relies on:
- Satellite-based irradiance measurements (GHI, DNI, DHI)
- Ground-based solar production meters
- Temperature sensors
- Optional: Soiling sensors, pyranometers

## Technical Specifications

- **Language**: Clarity (Stacks blockchain)
- **Network**: Stacks mainnet/testnet compatible
- **Storage**: On-chain data storage for critical measurements
- **Access Control**: Role-based permissions for data submission
- **Precision**: Fixed-point arithmetic for financial calculations

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/dansuccess578-boop/Rooftop-Solar-Performance-Surety.git
cd Rooftop-Solar-Performance-Surety

# Install dependencies
npm install

# Run contract checks
clarinet check

# Run tests
npm test
```

### Contract Deployment

```bash
# Deploy to testnet
clarinet deploy --testnet

# Deploy to mainnet
clarinet deploy --mainnet
```

## Testing

The project includes comprehensive unit tests for each contract:

```bash
# Run all tests
npm test

# Run specific contract tests
npm test -- irradiance-oracle
npm test -- performance-ratio
npm test -- surety-release
```

## Security Considerations

- Oracle data sources must be trusted and verified
- Access control enforced for data submission
- Bond amounts locked until release conditions verified
- Emergency functions restricted to contract owner
- All financial calculations use safe math operations

## Future Enhancements

- Integration with multiple oracle networks
- Advanced degradation modeling
- Weather-based adjustment factors
- Multi-party signature requirements for releases
- Automated dispute resolution mechanisms

## License

MIT License

## Contributing

Contributions welcome! Please open an issue or submit a pull request.

## Contact

For questions or support, please open an issue on GitHub.

## Disclaimer

This smart contract system is provided as-is. Users should conduct thorough testing and auditing before deploying to production environments. Performance guarantees depend on accurate data sources and proper configuration.
