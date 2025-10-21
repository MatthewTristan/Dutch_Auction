use aiken/collection/dict.{Dict}
use aiken/collection/list
use aiken/crypto.{DataHash}
use aiken/interval
use aiken/math/rational
use cardano/address.{Address, Script}
use cardano/assets.{AssetName, PolicyId, Value}
use cardano/transaction.{
  DatumHash, InlineDatum, Input, Output, OutputReference, Transaction,
}
use types.{
  Advance, Asset, Burn, Dutch_Actuion_Datum, Dutch_Auction_Redeemer, Mint_NFT,
  Purchase,
}

validator dutch_auction(
  decay_rate: Int,
  time_step: Int,
  output_reference: OutputReference,
) {
  spend(
    datum: Option<Dutch_Actuion_Datum>,
    redeemer: Dutch_Auction_Redeemer,
    own_ref: OutputReference,
    self: Transaction,
  ) {
    expect Some(datum) = datum
    when redeemer is {
      Purchase -> evaluate_purchase(datum, own_ref, self)
      Advance -> evaluate_advance(datum, own_ref, decay_rate, time_step, self)
      Burn -> evaluate_burn_spend(datum, own_ref, self)
      _ -> fail
    }
  }

  mint(
    redeemer: Dutch_Auction_Redeemer,
    script_policy: PolicyId,
    self: Transaction,
  ) {
    //Must mint one token as an NFT.
    //An input must be the parameterized Output Reference
    //The NFT must be paid to this address (the spending validator has the same hash as the policy_id)
    //It must contain a datum with the price, the asset, and the end boundary
    //After this transaction goes through, the dutch auction is initiated.
    //The NFT minted from this redeemer acts as an auction identifier
    //let Transaction { mint, inputs, outputs, datums, .. } = self
    let nft_asset = Asset { policy_id: script_policy, asset_name: "" }
    when redeemer is {
      Mint_NFT ->
        evaluate_mint(self, nft_asset, script_policy, output_reference)
      //allow burn when the sale is finished to burn the NFT and collect the ADA attached to it.
      Burn -> evaluate_burn(self, nft_asset, script_policy)
      _ -> fail
    }
  }

  else(_) {
    fail
  }
}

pub fn evaluate_mint(
  transaction: Transaction,
  nft: Asset,
  policy: PolicyId,
  out_ref: OutputReference,
) -> Bool {
  let Transaction { mint, inputs, outputs, datums, .. } = transaction
  let nft_output: Output = get_output_with_nft(outputs, nft)
  let script_address = address.from_script(policy)
  expect _output_datum: Dutch_Actuion_Datum =
    get_typed_datum(nft_output, outputs, datums)
  and {
    is_minting_nft_with_name(mint, policy, "")?,
    check_out_ref(inputs, out_ref)?,
    (nft_output.address == script_address)?,
  }
}

pub fn evaluate_burn(
  transaction: Transaction,
  nft: Asset,
  policy: PolicyId,
) -> Bool {
  let Transaction { inputs, outputs, datums, .. } = transaction
  expect Some(script_input) =
    list.find(
      inputs,
      fn(input: Input) {
        assets.quantity_of(input.output.value, policy, nft.asset_name) == 1
      },
    )
  or {
    only_ada_left(script_input)?,
    evaluate_auction_end(script_input, outputs, datums)?,
  }
  //evalute auction end must be the last  check called here because of nested expects in the function would cause any other "or" checks to be missed.
}

//Burn is allowed if there is no amount of the asset in the Output reference for the script input
//OR the final time has elapsed
//In both cases, the nft cannot be in the outputs.
pub fn evaluate_burn_spend(
  datum: Dutch_Actuion_Datum,
  own_ref: OutputReference,
  tansaction: Transaction,
) -> Bool {
  //first need to get the policy Id from the input
  let Transaction { inputs, validity_range, .. } = tansaction
  let Dutch_Actuion_Datum { asset, .. } = datum
  expect Some(script_input) =
    list.find(inputs, fn(input: Input) { input.output_reference == own_ref })

  //let script_address: Address = script_input.output.address
  //expect Script(script_hash) = script_address.payment_credential
  //let nft_asset = Asset { policy_id: script_hash, asset_name: "" }
  let input_has_no_assets =
    assets.quantity_of(
      script_input.output.value,
      asset.policy_id,
      asset.asset_name,
    ) == 0
  or {
    input_has_no_assets,
    interval.is_entirely_after(validity_range, datum.final_time),
  }
}

fn only_ada_left(input: Input) -> Bool {
  //check that there is only one policy and that it is ADA.
  let flattened_no_ada =
    assets.without_lovelace(input.output.value)
      |> assets.flatten
  list.count(flattened_no_ada, fn(tuple) -> Bool { True }) == 1
  //If there is only one asset in a UTxO, then that asset is ADA
}

//
fn evaluate_auction_end(
  script_input: Input,
  outputs: List<Output>,
  datums: Dict<DataHash, Data>,
) -> Bool {
  //check that the complete amount of the leftover tokens is sent to the beneficiary
  // Only one beneficiary output
  //check that the end bound is greater than or equal to the final time

  //get the datum from the input
  let input_datum = get_typed_datum(script_input.output, outputs, datums)
  let Dutch_Actuion_Datum { asset, end_bound, beneficiary, final_time, .. } =
    input_datum
  expect
    list.count(outputs, fn(output) -> Bool { output.address == beneficiary }) == 1
  expect Some(beneficiary_output) =
    list.find(outputs, fn(output) -> Bool { output.address == beneficiary })
  let script_input_count =
    assets.quantity_of(
      script_input.output.value,
      asset.policy_id,
      asset.asset_name,
    )
  let beneficiary_output_count =
    assets.quantity_of(
      beneficiary_output.value,
      asset.policy_id,
      asset.asset_name,
    )
  and {
    (end_bound >= final_time)?,
    (beneficiary_output_count == script_input_count)?,
  }
}

//Goals when evaluating a purchase:
// The ADA needed to purchase is being sent to the beneficiary
// The purchased assets are not being paid back to the script
// The change for the purchased assets are being paid back to the script
// The input and output datums remain the same, no value has changed.
// The end time has not elapsed
// ensure the beneficiary is not in the inputs
// ensure there is one output going to the beneficiary
// The nft is paid back to the script
pub fn evaluate_purchase(
  datum: Dutch_Actuion_Datum,
  own_ref: OutputReference,
  self: Transaction,
) {
  let Transaction { inputs, outputs, datums, validity_range, .. } = self
  let Dutch_Actuion_Datum { price, asset, end_bound, beneficiary, .. } = datum
  expect Some(script_input) =
    list.find(inputs, fn(input: Input) { input.output_reference == own_ref })
  let script_address: Address = script_input.output.address
  expect Script(script_hash) = script_address.payment_credential
  let nft_asset = Asset { policy_id: script_hash, asset_name: "" }
  let script_output: Output = get_output_with_nft(outputs, nft_asset)
  let output_datum: Dutch_Actuion_Datum =
    get_typed_datum(script_output, outputs, datums)
  expect Some(beneficiary_output) =
    list.find(outputs, fn(output) { output.address == beneficiary })
  let total_lovelace = assets.lovelace_of(beneficiary_output.value)
  let total_change =
    assets.quantity_of(script_output.value, asset.policy_id, asset.asset_name)
  let bought_assets = total_lovelace / price
  and {
    //beneficiary is not in the inputs
    list.all(inputs, fn(input) { input.output.address != beneficiary })?,
    (list.count(outputs, fn(output) { output.address == beneficiary }) == 1)?,
    (output_datum == datum)?,
    (total_change == assets.quantity_of(
      script_input.output.value,
      asset.policy_id,
      asset.asset_name,
    ) - bought_assets)?,
    assets.quantity_of(
      script_output.value,
      nft_asset.policy_id,
      nft_asset.asset_name,
    ) == 1,
    interval.is_entirely_before(validity_range, end_bound)?,
  }
}

//Goals when evaluating an advance in the dutch auction:
//All assets are paid back to the script
//The price is updated according to the decay rate
//The end time has elapsed
//The end time is updated accordingly
//The asset remains the same
//The beneficiary remains the same
pub fn evaluate_advance(
  datum: Dutch_Actuion_Datum,
  own_ref: OutputReference,
  decay_rate: Int,
  time_step: Int,
  self: Transaction,
) {
  let Transaction { inputs, outputs, datums, validity_range, .. } = self
  expect Some(script_input) =
    list.find(inputs, fn(input: Input) { input.output_reference == own_ref })
  let script_address: Address = script_input.output.address
  expect Script(script_hash) = script_address.payment_credential
  let nft_asset = Asset { policy_id: script_hash, asset_name: "" }
  let script_output: Output = get_output_with_nft(outputs, nft_asset)
  let output_datum: Dutch_Actuion_Datum =
    get_typed_datum(script_output, outputs, datums)
  let input_asset_count =
    assets.quantity_of(
      script_input.output.value,
      datum.asset.policy_id,
      datum.asset.asset_name,
    )
  let output_asset_count =
    assets.quantity_of(
      script_output.value,
      datum.asset.policy_id,
      datum.asset.asset_name,
    )
  expect Some(decay_factor) = rational.new(1000 - decay_rate, 1000)
  let price_as_rational = rational.from_int(datum.price)
  let product_rational = rational.mul(decay_factor, price_as_rational)
  let new_price = rational.floor(product_rational)
  and {
    interval.is_entirely_after(validity_range, datum.end_bound)?,
    (script_input.output.value == script_output.value)?,
    (input_asset_count == output_asset_count)?,
    (output_datum.asset == datum.asset)?,
    (output_datum.beneficiary == datum.beneficiary)?,
    (output_datum.end_bound == datum.end_bound + time_step)?,
    (output_datum.price == new_price)?,
  }
}

//Helpers
fn is_minting_nft_with_name(
  mint: Value,
  policy_id: PolicyId,
  name: AssetName,
) -> Bool {
  assets.quantity_of(mint, policy_id, name) == 1
}

fn check_out_ref(inputs: List<Input>, tx_input_out_ref: OutputReference) -> Bool {
  expect Some(_) = list.at(inputs, 0)
  list.any(inputs, fn(input) { input.output_reference == tx_input_out_ref })
}

fn get_output_with_nft(outputs: List<Output>, nft: Asset) -> Output {
  expect Some(output) =
    list.find(
      outputs,
      fn(output) -> Bool { value_quantity_is_one(output.value, nft) },
    )
  output
}

fn value_quantity_is_one(value: Value, asset: Asset) -> Bool {
  assets.quantity_of(value, asset.policy_id, asset.asset_name) == 1
}

fn get_typed_datum(
  output: Output,
  outputs: List<Output>,
  datums: Dict<DataHash, Data>,
) -> Dutch_Actuion_Datum {
  let data: Data = get_datum(output, outputs, datums)
  expect datum: Dutch_Actuion_Datum = data
  datum
}

fn get_datum(
  output: Output,
  outputs: List<Output>,
  datums: Dict<DataHash, Data>,
) -> Data {
  when output.datum is {
    DatumHash(hash) ->
      when transaction.find_datum(outputs, datums, hash) is {
        Some(data) -> data
        _ -> fail
      }
    InlineDatum(data) -> data
    _ -> fail
  }
}
