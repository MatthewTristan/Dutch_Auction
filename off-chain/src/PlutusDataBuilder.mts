import {
    Data,
    Constr,
    AddressDetails,
    Credential,
    LucidEvolution,
    OutRef,
    PolicyId,
    getAddressDetails
  } from "@lucid-evolution/lucid"

export type Asset = {
    token_name: string,
    policy_id: PolicyId
}


export class PlutusDataBuilder {

    lucid: LucidEvolution

    constructor(lucid: LucidEvolution) {
      this.lucid = lucid
    }

    public constructOutputReference(out_ref: OutRef): Data {
        return new Constr<Data>(0, [out_ref.txHash,  BigInt(out_ref.outputIndex)])
        
    }

    public constructAddress(address: string): Data {
        let address_details: AddressDetails = getAddressDetails(address)
        let paymentCredential: Data = []
        let stakeCredential: Data = []
        if (address_details.paymentCredential) {
            paymentCredential = this.getCredentialAsData(address_details.paymentCredential)
        }
        //assumes a stake credential is not using a Pointer
        if (address_details.stakeCredential) {
            stakeCredential = new Constr<Data>(0, [
                new Constr<Data>(0, [this.getCredentialAsData(address_details.stakeCredential)])
            ])
        } else {
            stakeCredential = new Constr<Data>(1, [])
        }
        return new Constr<Data>(0, [paymentCredential, stakeCredential])
    }

    public buildSingleMultiSigObj(pubkeyHash: string): Data {
        return new Constr<Data>(0, [pubkeyHash])
    }

    public buildAllOfMultiSig(pubKeyHashes: string[]): Data {
        let signatures : Data[] = []
        pubKeyHashes.forEach( (pkh) => {signatures.push(this.buildSingleMultiSigObj(pkh))})
        return new Constr<Data>(1, signatures)
    }

    public buildAnyOfMultiSig(pubKeyHashes: string[]): Data {
        let signatures : Data[] = []
        pubKeyHashes.forEach( (signature) => {signatures.push(new Constr<Data>(0, [signature]))})
        return new Constr<Data>(2, signatures)
    }

    public buildAtLeastMultiSig(pubKeyHashes: string[], atLeast: number): Data {
        let signatures : Data[] = []
        pubKeyHashes.forEach( (signature) => {signatures.push(new Constr<Data>(0, [signature]))})
        return new Constr<Data>(3, [BigInt(atLeast), signatures])
    }

    public getAssetAsData(asset: Asset): Data {
        return new Constr<Data>(0, [asset.policy_id, asset.token_name])
    }

    public getInlineStakeCredential(stake_credential: Credential) {
        let constr_index = 0;
        if (stake_credential.type === "Script") constr_index = 1 
        return new Constr<Data>(0, [
            new Constr<Data>(constr_index, [stake_credential.hash])
        ])
    }

    //assumes that datums used are inlined
    public buildDestination(address: string, data?: Data, inline?: boolean ): Data {
        let address_obj = this.constructAddress(address)
        let datum = new Constr<Data>(0, []) //no datum
        if (data) datum = new Constr<Data>(2, [data as Data])
        return new Constr<Data>(0, [address_obj, datum])
    }

    private getCredentialAsData(credential: Credential): Data {
        let constructor = 0
        if (credential.type === "Key") constructor = 0
        if (credential.type === "Script") constructor = 1
        return new Constr<Data>(constructor, [credential.hash])
    }

}