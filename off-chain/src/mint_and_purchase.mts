import { Lucid, Blockfrost, walletFromSeed,  OutRef, fromText, UTxO, Emulator } from "@lucid-evolution/lucid"
import { Dutch_Auction_Datum, Dutch_Auction_Instance, Dutch_Auction_Parameters } from "./Dutch_Auction.mjs";
import { CustomProvider } from "./custom_provider.mjs";

const lucid = await Lucid(
    new CustomProvider("https://cardano-preview.blockfrost.io/api/v0/", "previewZ39RJg7dNXocZvfFL2Jry3xGZaApyprK"),
    "Preview"
  );
lucid.selectWallet.fromSeed("like script culture sting guilt ecology corn design season offer parade mimic monster resource prosper region flag island clog way child already grief suspect",
  {addressType: "Base"}
)
let address = await lucid.wallet().address()
let utxo  = (await lucid.utxosAt(address))[0]
console.log(await lucid.utxosAt(address))
const params : Dutch_Auction_Parameters = {
  decay_rate: 50n,
  time_step: 5000n,
  out_ref: {
    txHash: utxo.txHash,
    outputIndex: utxo.outputIndex
  }
}

const one_minute = 60_000
const now = Date.now()

const datum : Dutch_Auction_Datum = {
  price: 5_000_000n,
  asset: {
    policy_id: "f5775e1b96cc295486854861943ffdb1924d921ea12021971f5e8c9b",
    token_name: "5553444d"
  },
  end_bound: BigInt(now + (one_minute*6)),
  beneficiary: "addr_test1qp6vnapkkwpxumzd8qq5ewmpl5342e8y6hlkkcruuvrq0ydm0kxqpdht6s44r5devr6upnq2cv9gwgy77xnj63vu4ufq3fkmtg",
  final_time: BigInt(now + (one_minute * 30))
}

const auction_instance : Dutch_Auction_Instance = new Dutch_Auction_Instance(params, lucid)

let tx = await auction_instance.construct_mint_transaction(datum, 10n)
let tx_comp = await tx.complete()
let tx_signed = await tx_comp.sign.withWallet().complete()
let hash = await tx_signed.submit()
await lucid.awaitTx(hash)
console.log(hash)
tx = await auction_instance.construct_purchase_transaction(address, 3n)
tx_comp = await tx.complete()
tx_signed = await tx_comp.sign.withWallet().complete()
console.log(tx_signed.toCBOR())
hash = await tx_signed.submit()
await lucid.awaitTx(hash)



