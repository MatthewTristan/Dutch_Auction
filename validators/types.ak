use cardano/address.{Address}
use cardano/assets.{AssetName, PolicyId}

pub type Dutch_Actuion_Datum {
  price: Int,
  //the amount of lovelace needed to buy the asset
  asset: Asset,
  end_bound: Int,
  beneficiary: Address,
  final_time: Int,
}

pub type Asset {
  policy_id: PolicyId,
  asset_name: AssetName,
}

pub type Dutch_Auction_Redeemer {
  Mint_NFT
  Purchase
  Advance
  Burn
}
