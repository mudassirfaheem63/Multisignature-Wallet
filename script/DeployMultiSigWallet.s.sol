// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script} from "forge-std/Script.sol";
import {console2} from "forge-std/console2.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";

contract DeployMultiSigWallet is Script {
    function run() external returns (MultiSigWallet) {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        // Replace these with your actual owner addresses
        address[] memory owners = new address[](3);

        owners[0] = vm.envAddress("OWNER_1");
        owners[1] = vm.envAddress("OWNER_2");
        owners[2] = vm.envAddress("OWNER_3");

        uint256 requiredApprovals = 2;

        vm.startBroadcast(deployerPrivateKey);

        MultiSigWallet wallet = new MultiSigWallet(owners, requiredApprovals);

        vm.stopBroadcast();

        console2.log("MultiSigWallet deployed at:", address(wallet));
        console2.log("Required approvals:", requiredApprovals);

        return wallet;
    }
}
