import { Blockfrost, OutRef, Assets, Address, PolicyId,getAddressDetails, LucidEvolution, Script, Constr, Data, Datum, applyParamsToScript, applyDoubleCborEncoding, mintingPolicyToId, validatorToAddress, OutputDatum, TxBuilder, Unit, datumToHash, fromText, TxBuilderError } from "@lucid-evolution/lucid"
import scripts from "../../plutus.json" assert { type: "json" }
import { PlutusDataBuilder, Asset } from "./PlutusDataBuilder.mjs"
import { CustomProvider } from "./custom_provider.mjs"

export type Dutch_Auction_Parameters = {
    decay_rate: bigint,
    time_step: bigint,
    out_ref: OutRef
}
/*
const asset_schema = Data.Object({
    policy_id: Data.Bytes(),
    asset_name: Data.Bytes()
})

const VerificationKeySchema = Data.Bytes()
const ScriptHashSchema = Data.Bytes()

const payment_credential_schema = Data.Enum([
    VerificationKeySchema,
    ScriptHashSchema,
])

const credential_schema = payment_credential_schema

const stake_credential_schema = Data.Nullable(
    Data.Enum([
        credential_schema,
        Data.Object({
            slot_number: Data.Integer(),
            transaction_inudex: Data.Integer(),
            certificate_index: Data.Integer()
        })
    ])
)

const address_schema = Data.Object({
    payment_credential: payment_credential_schema,
    stake_credential: stake_credential_schema
})

const DutchDatumSchema = Data.Object({
    price: Data.Integer(),
    asset: asset_schema,
    end_bound: Data.Integer(),
    beneficiary: address_schema,
    final_time: Data.Integer()
    })

export type DutchDatumSchema = Data.Static<typeof DutchDatumSchema>;
export const DutchDatumType = DutchDatumSchema as unknown as DutchDatumSchema;
*/

export type Dutch_Auction_Datum = {
    price: bigint,
    asset: Asset,
    end_bound: bigint,
    beneficiary: Address,
    final_time: bigint
}

const network = "Preprod"


export class Dutch_Auction_Instance {

    private lucid: LucidEvolution
    private params: Dutch_Auction_Parameters
    private asset_unit: Unit
    private script: Script
    private address: Address
    private data_builder: PlutusDataBuilder
    private nft_unit: Unit
    private provider: CustomProvider
    private beneficiary: Address
    private currentDatum: Dutch_Auction_Datum

    public constructor(params: Dutch_Auction_Parameters, lucid: LucidEvolution) {
        this.lucid = lucid
        this.params = params
        let script_before_params = scripts.validators.find( (v) => v.title === "dutch_auction.dutch_auction.spend")!.compiledCode
        this.data_builder = new PlutusDataBuilder(lucid)
        let param_as_data = [
            params.decay_rate,
            params.time_step,
            this.data_builder.constructOutputReference(params.out_ref)
        ]
        const applied = applyParamsToScript(applyDoubleCborEncoding(script_before_params), param_as_data)
        this.script = {
            type: "PlutusV3",
            script: applyDoubleCborEncoding(applied)
        }
        
        this.nft_unit = mintingPolicyToId(this.script)
        this.provider =  this.lucid.config().provider! as CustomProvider
        this.address = validatorToAddress(network, this.script)
        console.log(params.out_ref)
    }

    public async construct_mint_transaction(datum_data: Dutch_Auction_Datum, asset_amount: bigint): Promise<TxBuilder> {
        let redeemer = new Constr<Data>(0,[])
        const address = validatorToAddress(network, this.script)
        let datum = this.build_Datum(datum_data)
        let output_datum: OutputDatum = {
            kind: "inline",
            value: Data.to(datum)
        }
        let mint_assets: Assets = {[this.nft_unit]: 1n}
        let payment_assets = asset_amount > 0 ? {[this.nft_unit]: 1n,
            [datum_data.asset.policy_id+ datum_data.asset.token_name]: asset_amount
        } :  {[this.nft_unit] : 1n}
        console.log(await this.lucid.utxosByOutRef([this.params.out_ref]))
        let tx = this.lucid.newTx()
            .attach.MintingPolicy(this.script)
            .mintAssets(mint_assets, Data.to(redeemer))
            .collectFrom(await this.lucid.utxosByOutRef([this.params.out_ref]))
            .pay.ToContract(address, output_datum, payment_assets)
        this.asset_unit = datum_data.asset.policy_id + datum_data.asset.token_name
        this.beneficiary = datum_data.beneficiary
        this.currentDatum = datum_data
        return tx;
    }

    public async construct_purchase_transaction(purchaser_address: Address, numTokens: bigint) : Promise<TxBuilder> {
        let redeemer = new Constr<Data>(1,[])
        let instance_utxo = (await this.lucid.utxosAtWithUnit(this.address, this.nft_unit))[0]
        let datumHash = instance_utxo.datumHash ? instance_utxo.datumHash : datumToHash(instance_utxo.datum!)
        let datum_json : any = await this.provider.getDatumAsJson(datumHash)
        let price = BigInt(datum_json.fields[0].int)
        let amount_for_sale = instance_utxo.assets[this.asset_unit]
        let sale_change = amount_for_sale-numTokens
        let now = Date.now() 
        let tx = this.lucid.newTx()
                .attach.SpendingValidator(this.script)
                .collectFrom([instance_utxo], Data.to(redeemer))
                .pay.ToAddress(purchaser_address, {[this.asset_unit] : numTokens})
                .pay.ToContract(this.address, {
                    kind: "inline",
                    value: instance_utxo.datum!
                }, {
                    [this.nft_unit] : 1n,
                    [this.asset_unit] : sale_change
                })
                .pay.ToAddress(this.beneficiary, {['lovelace'] : numTokens*price})
                .validTo(now + 60_000)
        return tx
    }

    public async construct_advance_transaction(): Promise<TxBuilder> {
        let redeemer = new Constr<Data>(2,[])
        let instance_utxo = (await this.lucid.utxosAtWithUnit(this.address, this.nft_unit))[0]
        let ratio = Number(1000n-this.params.decay_rate)/1000
        let new_price = BigInt((Number(this.currentDatum.price)*ratio))
        let new_end_bound = (this.currentDatum.end_bound + this.params.time_step)
        let new_datum_data: Dutch_Auction_Datum = {
            price: new_price,
            asset: this.currentDatum.asset,
            end_bound: new_end_bound,
            beneficiary: this.currentDatum.beneficiary,
            final_time: this.currentDatum.final_time
        }
        let amount_for_sale = instance_utxo.assets[this.asset_unit]
        let new_datum = this.build_Datum(new_datum_data)
        let tx = this.lucid.newTx()
            .attach.SpendingValidator(this.script)
            .collectFrom([instance_utxo], Data.to(redeemer))
            .pay.ToContract(this.address, {
                kind: "inline",
                value: Data.to(new_datum)
            }, {
                [this.nft_unit] : 1n,
                [this.asset_unit] : amount_for_sale
            })
            .validFrom(Number(this.currentDatum.end_bound+1000n))
        return tx;
    }

    public async construct_burn_transaction(): Promise<TxBuilder> {
        let redeemer = new Constr<Data>(3,[])
        let instance_utxo = (await this.lucid.utxosAtWithUnit(this.address, this.nft_unit))[0]
        let mint_assets: Assets = {[this.nft_unit]: -1n}
        
        let tx = this.lucid.newTx()
            .attach.SpendingValidator(this.script)
            .collectFrom([instance_utxo], Data.to(redeemer))
            .mintAssets(mint_assets, Data.to(redeemer))
            .validFrom(Date.now()-10000)
        let asset_count = instance_utxo.assets[this.asset_unit]
        if (asset_count > 0){
            tx.pay.ToAddress(this.beneficiary, {[this.asset_unit] : asset_count})    
        }
        return tx
            
    }

    private build_Datum(datum_data: Dutch_Auction_Datum): Constr<Data>{
        return new Constr<Data>(0, [
            datum_data.price,
            this.data_builder.getAssetAsData(datum_data.asset),
            datum_data.end_bound,
            this.data_builder.constructAddress(datum_data.beneficiary),
            datum_data.final_time
        ])
    }



}