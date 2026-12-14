// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {MultiSigWallet} from "../src/MultiSigWallet.sol";

contract MultiSigWalletTest is Test {
    MultiSigWallet wallet;

    address alice = makeAddr("alice");
    address bob = makeAddr("bob");
    address charlie = makeAddr("charlie");
    address recipient = makeAddr("recipient");

    function setUp() public {
        address[] memory owners = new address[](3);

        owners[0] = alice;
        owners[1] = bob;
        owners[2] = charlie;

        wallet = new MultiSigWallet(owners, 2);

        vm.deal(address(wallet), 10 ether);
    }

    function testInitialOwners() public view {
        assertEq(wallet.getOwners().length, 3);
        assertEq(wallet.requiredApprovals(), 2);
        assertTrue(wallet.isOwner(alice));
        assertTrue(wallet.isOwner(bob));
        assertTrue(wallet.isOwner(charlie));
    }

    function testSubmitTransaction() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        assertEq(wallet.getTransactionCount(), 1);
    }

    function testApproveTransaction() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.prank(bob);
        wallet.approveTransaction(0);

        assertEq(wallet.getApprovalCount(0), 2);
    }

    function testExecuteTransaction() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.prank(bob);
        wallet.approveTransaction(0);

        vm.prank(charlie);
        wallet.executeTransaction(0);

        assertEq(recipient.balance, 1 ether);
        assertTrue(wallet.getTransaction(0).executed);
    }

    function testRevokeApproval() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.prank(alice);
        wallet.revokeApproval(0);

        assertEq(wallet.getApprovalCount(0), 0);
    }

    function testCannotApproveTwice() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.expectRevert("Already approved");
        vm.prank(alice);
        wallet.approveTransaction(0);
    }

    function testCannotExecuteWithoutEnoughApprovals() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.expectRevert("Not enough approvals");
        vm.prank(alice);
        wallet.executeTransaction(0);
    }

    function testOnlyOwnerCanSubmit() public {
        address outsider = makeAddr("outsider");

        vm.expectRevert("Not an owner");
        vm.prank(outsider);
        wallet.submitTransaction(recipient, 1 ether, "");
    }

    function testCannotExecuteTwice() public {
        vm.prank(alice);
        wallet.submitTransaction(recipient, 1 ether, "");

        vm.prank(alice);
        wallet.approveTransaction(0);

        vm.prank(bob);
        wallet.approveTransaction(0);

        vm.prank(alice);
        wallet.executeTransaction(0);

        vm.expectRevert("Already executed");
        vm.prank(alice);
        wallet.executeTransaction(0);
    }

    function testCannotDeployWithDuplicateOwners() public {
        address[] memory owners = new address[](2);
        owners[0] = alice;
        owners[1] = alice;

        vm.expectRevert("Duplicate owner");
        new MultiSigWallet(owners, 2);
    }

    function testCannotDeployWithInvalidThreshold() public {
        address[] memory owners = new address[](2);
        owners[0] = alice;
        owners[1] = bob;

        vm.expectRevert("Invalid threshold");
        new MultiSigWallet(owners, 3);
    }

    function testDeposit() public {
        vm.deal(alice, 2 ether);

        vm.prank(alice);
        wallet.deposit{value: 1 ether}();

        assertEq(address(wallet).balance, 11 ether);
    }
}
