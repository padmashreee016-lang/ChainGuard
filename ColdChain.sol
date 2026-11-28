// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title ColdChain - tamper-proof cold-chain monitoring for IoT shipments
/// @notice IoT gateways log sensor readings and AI verdicts. The contract counts
///         temperature breaches and automatically rejects a shipment after MAX_VIOLATIONS.
/// @dev Temperatures are stored in tenths of a degree Celsius (52 = 5.2 C, -180 = -18.0 C).
///      AI scores are stored as score * 1000 (640 = 0.640).
contract ColdChain {
    enum Status { IN_TRANSIT, AT_RISK, REJECTED, DELIVERED }

    struct Shipment {
        string product;
        int16 minTemp;
        int16 maxTemp;
        uint16 violations;
        uint256 readings;
        Status status;
        bool exists;
    }

    address public owner;
    uint16 public constant MAX_VIOLATIONS = 5;

    mapping(string => Shipment) public shipments;
    mapping(address => bool) public authorizedDevices;

    event ShipmentRegistered(string id, string product, int16 minTemp, int16 maxTemp);
    event ReadingLogged(string id, int16 temp, uint16 humidity, uint16 aiScore, bytes32 dataHash);
    event TemperatureBreach(string id, int16 temp, uint16 violations);
    event AIAnomalyFlagged(string id, uint16 aiScore);
    event RiskCleared(string id);
    event ShipmentRejected(string id, uint16 violations);
    event ShipmentDelivered(string id);

    modifier onlyOwner() {
        require(msg.sender == owner, "Only owner");
        _;
    }

    /// Only registered IoT gateways (or the owner) may write sensor data.
    modifier onlyDevice() {
        require(authorizedDevices[msg.sender] || msg.sender == owner, "Device not authorized");
        _;
    }

    constructor() {
        owner = msg.sender;
    }

    function authorizeDevice(address device, bool allowed) external onlyOwner {
        authorizedDevices[device] = allowed;
    }

    function registerShipment(
        string calldata id,
        string calldata product,
        int16 minTemp,
        int16 maxTemp
    ) external onlyOwner {
        require(!shipments[id].exists, "Shipment already exists");
        require(minTemp < maxTemp, "Invalid range");
        shipments[id] = Shipment(product, minTemp, maxTemp, 0, 0, Status.IN_TRANSIT, true);
        emit ShipmentRegistered(id, product, minTemp, maxTemp);
    }

    /// @param dataHash SHA-256 hash of the full raw sensor payload kept off-chain
    function logReading(
        string calldata id,
        int16 temp,
        uint16 humidity,
        uint16 aiScore,
        bytes32 dataHash
    ) external onlyDevice {
        Shipment storage s = shipments[id];
        require(s.exists, "Unknown shipment");

        s.readings++;
        emit ReadingLogged(id, temp, humidity, aiScore, dataHash);

        if (s.status == Status.REJECTED || s.status == Status.DELIVERED) return;

        if (temp < s.minTemp || temp > s.maxTemp) {
            s.violations++;
            emit TemperatureBreach(id, temp, s.violations);
            if (s.violations >= MAX_VIOLATIONS) {
                s.status = Status.REJECTED;
                emit ShipmentRejected(id, s.violations);
            }
        }
    }

    /// Called by the gateway when the AI model flags an anomaly (early warning).
    function flagAnomaly(string calldata id, uint16 aiScore) external onlyDevice {
        Shipment storage s = shipments[id];
        require(s.exists, "Unknown shipment");
        if (s.status == Status.IN_TRANSIT) {
            s.status = Status.AT_RISK;
            emit AIAnomalyFlagged(id, aiScore);
        }
    }

    function clearRisk(string calldata id) external onlyDevice {
        Shipment storage s = shipments[id];
        require(s.exists, "Unknown shipment");
        if (s.status == Status.AT_RISK) {
            s.status = Status.IN_TRANSIT;
            emit RiskCleared(id);
        }
    }

    function markDelivered(string calldata id) external onlyOwner {
        Shipment storage s = shipments[id];
        require(s.exists, "Unknown shipment");
        require(s.status != Status.REJECTED, "Rejected shipment cannot be delivered");
        s.status = Status.DELIVERED;
        emit ShipmentDelivered(id);
    }

    function getStatus(string calldata id)
        external
        view
        returns (Status status, uint16 violations, uint256 readings)
    {
        Shipment storage s = shipments[id];
        require(s.exists, "Unknown shipment");
        return (s.status, s.violations, s.readings);
    }
}
