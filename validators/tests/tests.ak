use aiken/collection/dict.{empty}
use aiken/interval.{Finite, Interval, IntervalBound}
use cardano/address.{Address, Script, VerificationKey}
use cardano/assets.{Value}
use cardano/transaction.{
  InlineDatum, Input, NoDatum, Output, OutputReference, Transaction,
}
use dutch_auction as dutch_validator
use types.{Asset, Dutch_Actuion_Datum}

test mint_happy_path() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"

  let nft = Asset { policy_id: script_hash, asset_name: "" }
  // Things I need to test
  //  an output that contains the nft from the minting policy
  //  check that the output reference that the contract is parameterized is in the inputs
  //  check that the datum attached to the nft output has the correct shape.
  let nft_value = asset_to_value(nft, 1)
  let parameterized_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: Address {
          payment_credential: VerificationKey(#"05"),
          stake_credential: None,
        },
        value: assets.zero,
        datum: NoDatum,
        reference_script: None,
      },
    }

  let instance_output =
    Output {
      address: address.from_script(script_hash),
      value: nft_value,
      datum: InlineDatum(
        dutch_datum_to_data(
          Dutch_Actuion_Datum {
            price: 10_000_000,
            end_bound: 5_000,
            asset: nft,
            beneficiary: Address {
              payment_credential: VerificationKey(#"07"),
              stake_credential: None,
            },
            final_time: 20_000,
          },
        ),
      ),
      reference_script: None,
    }

  let transaction =
    Transaction {
      inputs: [parameterized_input],
      reference_inputs: [],
      outputs: [instance_output],
      fee: 0,
      mint: nft_value,
      certificates: [],
      withdrawals: [],
      validity_range: interval.everything,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }
  dutch_validator.evaluate_mint(
    transaction,
    nft,
    script_hash,
    parameterized_input.output_reference,
  )
}

//
//
// I need an input that has the dutch auction datum
// An output that has the dutch_auction datum less the bought tokens
// An output paid to beneficiary with the needed ADA value
// An output paid to the purchaser
// 
// Buying 3 tokens, 10 ADA to the beneficiary, 
// 3 tokens to the purchaser
//
test purchase_happy_path() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let purchaser_address =
    Address {
      payment_credential: VerificationKey(#"09"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let standard_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: standard_datum,
        reference_script: None,
      },
    }

  let script_output_value =
    assets.merge(nft_value, asset_to_value(auction_asset, 7))
  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_output_value,
      datum: standard_datum,
      reference_script: None,
    }

  let beneficiary_output =
    Output {
      address: beneficiary_address,
      value: assets.from_lovelace(30_000_000),
      datum: NoDatum,
      reference_script: None,
    }

  let purchaser_output =
    Output {
      address: purchaser_address,
      value: asset_to_value(auction_asset, 3),
      datum: NoDatum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound { bound_type: Finite(0), is_inclusive: False },
      upper_bound: IntervalBound {
        bound_type: Finite(4_000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output, beneficiary_output, purchaser_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_purchase(
    dutch_auction_datum,
    script_input.output_reference,
    transaction,
  )
}

test purchase_cant_purchase_past_time() fail {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let purchaser_address =
    Address {
      payment_credential: VerificationKey(#"09"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let standard_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: standard_datum,
        reference_script: None,
      },
    }

  let script_output_value =
    assets.merge(nft_value, asset_to_value(auction_asset, 7))
  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_output_value,
      datum: standard_datum,
      reference_script: None,
    }

  let beneficiary_output =
    Output {
      address: beneficiary_address,
      value: assets.from_lovelace(30_000_000),
      datum: NoDatum,
      reference_script: None,
    }

  let purchaser_output =
    Output {
      address: purchaser_address,
      value: asset_to_value(auction_asset, 3),
      datum: NoDatum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output, beneficiary_output, purchaser_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_purchase(
    dutch_auction_datum,
    script_input.output_reference,
    transaction,
  )
}

test purchase_cant_change_datum() fail {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let purchaser_address =
    Address {
      payment_credential: VerificationKey(#"09"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let standard_datum_input =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: standard_datum_input,
        reference_script: None,
      },
    }

  let dutch_auction_datum_output =
    Dutch_Actuion_Datum {
      price: 11_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let standard_datum_output =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_output))

  let script_output_value =
    assets.merge(nft_value, asset_to_value(auction_asset, 7))
  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_output_value,
      datum: standard_datum_output,
      reference_script: None,
    }

  let beneficiary_output =
    Output {
      address: beneficiary_address,
      value: assets.from_lovelace(30_000_000),
      datum: NoDatum,
      reference_script: None,
    }

  let purchaser_output =
    Output {
      address: purchaser_address,
      value: asset_to_value(auction_asset, 3),
      datum: NoDatum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output, beneficiary_output, purchaser_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_purchase(
    dutch_auction_datum_output,
    script_input.output_reference,
    transaction,
  )
}

test advance_auction_state() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let decay_rate = 50
  let time_step = 1000
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let dutch_auction_datum_output =
    Dutch_Actuion_Datum {
      price: 9_500_000,
      end_bound: 5_000 + time_step,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let output_datum =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_output))

  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_input_value,
      datum: output_datum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_advance(
    dutch_auction_datum_input,
    script_input.output_reference,
    decay_rate,
    time_step,
    transaction,
  )
}

test advance_auction_state_cant_change_asset() fail {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let decay_rate = 50
  let time_step = 1000
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let dummy_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "Dummy" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let dutch_auction_datum_output =
    Dutch_Actuion_Datum {
      price: 9_500_000,
      end_bound: 5_000 + time_step,
      asset: dummy_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let output_datum =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_output))

  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_input_value,
      datum: output_datum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_advance(
    dutch_auction_datum_input,
    script_input.output_reference,
    decay_rate,
    time_step,
    transaction,
  )
}

test advance_auction_state_cant_change_beneficiary() fail {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let decay_rate = 50
  let time_step = 1000
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let purchaser_address =
    Address {
      payment_credential: VerificationKey(#"09"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let dutch_auction_datum_output =
    Dutch_Actuion_Datum {
      price: 9_500_000,
      end_bound: 5_000 + time_step,
      asset: auction_asset,
      beneficiary: purchaser_address,
      final_time: 20_000,
    }
  let output_datum =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_output))

  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_input_value,
      datum: output_datum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_advance(
    dutch_auction_datum_input,
    script_input.output_reference,
    decay_rate,
    time_step,
    transaction,
  )
}

test advance_auction_state_no_withdrawal() fail {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let decay_rate = 50
  let time_step = 1000
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let purchaser_address =
    Address {
      payment_credential: VerificationKey(#"09"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let auction_asset_value = asset_to_value(auction_asset, 10)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let dutch_auction_datum_output =
    Dutch_Actuion_Datum {
      price: 9_500_000,
      end_bound: 5_000 + time_step,
      asset: auction_asset,
      beneficiary: purchaser_address,
      final_time: 20_000,
    }
  let output_datum =
    InlineDatum(dutch_datum_to_data(dutch_auction_datum_output))
  let auction_asset_value = asset_to_value(auction_asset, 9)
  let script_output_value = assets.merge(nft_value, auction_asset_value)

  let script_output =
    Output {
      address: address.from_script(script_hash),
      value: script_output_value,
      datum: output_datum,
      reference_script: None,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(6000),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(7000),
        is_inclusive: True,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [script_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }

  dutch_validator.evaluate_advance(
    dutch_auction_datum_input,
    script_input.output_reference,
    decay_rate,
    time_step,
    transaction,
  )
}

test only_ada_left_burn() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 5_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: nft_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: interval.everything,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }
  dutch_validator.evaluate_burn(transaction, nft, script_hash)
}

test auction_ended() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset_value = asset_to_value(auction_asset, 9)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 21_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }
  let beneficiary_output =
    Output {
      address: beneficiary_address,
      value: auction_asset_value,
      datum: NoDatum,
      reference_script: None,
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [beneficiary_output],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: interval.everything,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }
  dutch_validator.evaluate_burn(transaction, nft, script_hash)
}

test spend_burn_auction_ended() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let auction_asset_value = asset_to_value(auction_asset, 9)
  let script_input_value = assets.merge(nft_value, auction_asset_value)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 21_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }

  let valid_interval: Interval<Int> =
    Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(20001),
        is_inclusive: False,
      },
      upper_bound: IntervalBound {
        bound_type: Finite(22000),
        is_inclusive: True,
      },
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: script_input_value,
        datum: input_datum,
        reference_script: None,
      },
    }

  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: valid_interval,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }
  dutch_validator.evaluate_burn_spend(
    dutch_auction_datum_input,
    script_input.output_reference,
    transaction,
  )
}

test spend_burn_asset_sold_out() {
  let script_hash =
    #"0000000000000000000000000000000000000000000000000000000000000002"
  let auction_asset_policy_id =
    #"0000000000000000000000000000000000000000000000000000000000000005"
  let auction_asset =
    Asset { policy_id: auction_asset_policy_id, asset_name: "" }
  let beneficiary_address =
    Address {
      payment_credential: VerificationKey(#"08"),
      stake_credential: None,
    }
  let nft = Asset { policy_id: script_hash, asset_name: "" }
  let nft_value = asset_to_value(nft, 1)
  let dutch_auction_datum_input =
    Dutch_Actuion_Datum {
      price: 10_000_000,
      end_bound: 19_000,
      asset: auction_asset,
      beneficiary: beneficiary_address,
      final_time: 20_000,
    }
  let input_datum = InlineDatum(dutch_datum_to_data(dutch_auction_datum_input))
  let script_input =
    Input {
      output_reference: OutputReference {
        transaction_id: #"0000000000000000000000000000000000000000000000000000000000000001",
        output_index: 0,
      },
      output: Output {
        address: address.from_script(script_hash),
        value: nft_value,
        datum: input_datum,
        reference_script: None,
      },
    }
  let transaction =
    Transaction {
      inputs: [script_input],
      reference_inputs: [],
      outputs: [],
      fee: 0,
      mint: assets.zero,
      certificates: [],
      withdrawals: [],
      validity_range: interval.everything,
      extra_signatories: [],
      redeemers: [],
      datums: empty,
      id: #"0000000000000000000000000000000000000000000000000000000000000000",
      votes: [],
      proposal_procedures: [],
      current_treasury_amount: None,
      treasury_donation: None,
    }
  dutch_validator.evaluate_burn_spend(
    dutch_auction_datum_input,
    script_input.output_reference,
    transaction,
  )
}

//Credit to Sundae Labs Sundae v3 contracts https://github.com/SundaeSwap-finance/sundae-contracts
pub fn script_address(hash: ByteArray) -> Address {
  Address { payment_credential: Script(hash), stake_credential: None }
}

pub fn wallet_address(hash: ByteArray) -> Address {
  Address(VerificationKey(hash), None)
}

pub fn dutch_datum_to_data(datum: Dutch_Actuion_Datum) -> Data {
  expect data: Data = datum
  data
}

pub fn asset_to_value(asset: Asset, amount: Int) -> Value {
  assets.from_asset(asset.policy_id, asset.asset_name, amount)
}
