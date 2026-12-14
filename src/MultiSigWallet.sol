// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

contract MultiSigWallet {
    // Wallet owners
    address[] private owners;

    // Check whether an address is an owner
    mapping(address => bool) public isOwner;

    // Number of approvals required
    uint256 public requiredApprovals;

    // Transaction structure
    struct Transaction {
        address to;
        uint256 value;
        bytes data;
        bool executed;
        uint256 approvalCount;
    }

    // All submitted transactions
    Transaction[] private transactions;

    // Track approvals:
    // transactionId => owner => approved
    mapping(uint256 => mapping(address => bool))
        public approved;

    // EIP-712 (must match the domain and types used in index.js)
    bytes32 public immutable DOMAIN_SEPARATOR;

    bytes32 private constant DOMAIN_TYPEHASH = keccak256(
        "EIP712Domain(string name,string version,uint256 chainId,address verifyingContract)"
    );

    bytes32 private constant TRANSFER_TYPEHASH = keccak256(
        "Transfer(address to,uint256 amount,uint256 nonce)"
    );

    // A signature can be used once per owner per transaction,
    // so it cannot be replayed after the owner revokes
    mapping(uint256 => mapping(address => bool))
        private signatureUsed;

    // Events
    event Deposit(address indexed sender, uint256 amount);

    event TransactionSubmitted(
        uint256 indexed transactionId,
        address indexed submitter,
        address indexed to,
        uint256 value
    );

    event TransactionApproved(
        uint256 indexed transactionId,
        address indexed owner
    );

    event ApprovalRevoked(
        uint256 indexed transactionId,
        address indexed owner
    );

    event TransactionExecuted(
        uint256 indexed transactionId
    );

    // Only owners can call certain functions
    modifier onlyOwner() {
        require(isOwner[msg.sender], "Not an owner");
        _;
    }

    // Constructor
    constructor(
        address[] memory _owners,
        uint256 _requiredApprovals
    ) {
        require(_owners.length > 0, "No owners");
        require(
            _requiredApprovals > 0 &&
            _requiredApprovals <= _owners.length,
            "Invalid threshold"
        );

        for (uint256 i = 0; i < _owners.length; i++) {
            address owner = _owners[i];

            require(owner != address(0), "Zero address");
            require(!isOwner[owner], "Duplicate owner");

            isOwner[owner] = true;
            owners.push(owner);
        }

        requiredApprovals = _requiredApprovals;

        DOMAIN_SEPARATOR = keccak256(
            abi.encode(
                DOMAIN_TYPEHASH,
                keccak256("DAO Treasury"),
                keccak256("1"),
                block.chainid,
                address(this)
            )
        );
    }

    // Receive ETH directly
    receive() external payable {
        emit Deposit(msg.sender, msg.value);
    }

    // Deposit ETH through function
    function deposit() external payable {
        require(msg.value > 0, "Zero deposit");

        emit Deposit(msg.sender, msg.value);
    }

    // Submit a transaction
    function submitTransaction(
        address _to,
        uint256 _value,
        bytes calldata _data
    ) external onlyOwner {
        require(_to != address(0), "Invalid recipient");

        uint256 transactionId = transactions.length;

        transactions.push(
            Transaction({
                to: _to,
                value: _value,
                data: _data,
                executed: false,
                approvalCount: 0
            })
        );

        emit TransactionSubmitted(
            transactionId,
            msg.sender,
            _to,
            _value
        );
    }

    // Approve a transaction
    function approveTransaction(
        uint256 _transactionId
    ) external onlyOwner {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        Transaction storage transaction =
            transactions[_transactionId];

        require(!transaction.executed, "Already executed");
        require(
            !approved[_transactionId][msg.sender],
            "Already approved"
        );

        approved[_transactionId][msg.sender] = true;
        transaction.approvalCount++;

        emit TransactionApproved(
            _transactionId,
            msg.sender
        );
    }

    // Approve a transaction using an owner's EIP-712 signature
    // Anyone can submit it, the signer is the approver
    function approveWithSignature(
        uint256 _transactionId,
        bytes calldata _signature
    ) external {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        Transaction storage transaction =
            transactions[_transactionId];

        require(!transaction.executed, "Already executed");

        // The signature only covers to, amount and nonce,
        // so calls with data are not allowed here
        require(transaction.data.length == 0, "Data not allowed");
        require(_signature.length == 65, "Bad signature");

        // nonce = transaction id
        bytes32 structHash = keccak256(
            abi.encode(
                TRANSFER_TYPEHASH,
                transaction.to,
                transaction.value,
                _transactionId
            )
        );

        bytes32 digest = keccak256(
            abi.encodePacked("\x19\x01", DOMAIN_SEPARATOR, structHash)
        );

        address signer = ecrecover(
            digest,
            uint8(_signature[64]),
            bytes32(_signature[0:32]),
            bytes32(_signature[32:64])
        );

        require(isOwner[signer], "Not an owner");
        require(
            !approved[_transactionId][signer],
            "Already approved"
        );
        require(
            !signatureUsed[_transactionId][signer],
            "Signature already used"
        );

        signatureUsed[_transactionId][signer] = true;
        approved[_transactionId][signer] = true;
        transaction.approvalCount++;

        emit TransactionApproved(_transactionId, signer);
    }

    // Revoke an approval
    function revokeApproval(
        uint256 _transactionId
    ) external onlyOwner {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        Transaction storage transaction =
            transactions[_transactionId];

        require(!transaction.executed, "Already executed");
        require(
            approved[_transactionId][msg.sender],
            "Not approved"
        );

        approved[_transactionId][msg.sender] = false;
        transaction.approvalCount--;

        emit ApprovalRevoked(
            _transactionId,
            msg.sender
        );
    }

    // Execute transaction after required approvals
    function executeTransaction(
        uint256 _transactionId
    ) external onlyOwner {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        Transaction storage transaction =
            transactions[_transactionId];

        require(!transaction.executed, "Already executed");

        require(
            transaction.approvalCount >= requiredApprovals,
            "Not enough approvals"
        );

        // Mark executed before external call
        transaction.executed = true;

        (bool success, ) = transaction.to.call{
            value: transaction.value
        }(transaction.data);

        require(success, "Transaction failed");

        emit TransactionExecuted(_transactionId);
    }

    // Return all wallet owners
    function getOwners()
        external
        view
        returns (address[] memory)
    {
        return owners;
    }

    // Return transaction details
    function getTransaction(
        uint256 _transactionId
    )
        external
        view
        returns (Transaction memory)
    {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        return transactions[_transactionId];
    }

    // Return number of transactions
    function getTransactionCount()
        external
        view
        returns (uint256)
    {
        return transactions.length;
    }

    // Return approval count
    function getApprovalCount(
        uint256 _transactionId
    )
        external
        view
        returns (uint256)
    {
        require(
            _transactionId < transactions.length,
            "Invalid transaction"
        );

        return transactions[_transactionId].approvalCount;
    }
}