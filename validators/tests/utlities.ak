//Credit to Sundae Labs Sundae v3 contracts https://github.com/SundaeSwap-finance/sundae-contracts
use cardano/address.{Address, Script, VerificationKey}

pub fn script_address(hash: ByteArray) -> Address {
  Address { payment_credential: Script(hash), stake_credential: None }
}

pub fn wallet_address(hash: ByteArray) -> Address {
  Address(VerificationKey(hash), None)
}
