import { Blockfrost, DatumHash, Datum } from "@lucid-evolution/lucid";

export class CustomProvider extends Blockfrost {

    constructor(url: string, projectId: string){
        super(url, projectId)
    }

    async getDatumAsJson(datumHash: DatumHash): Promise<Datum> {
        const datum = await fetch(
          `${this.url}/scripts/datum/${datumHash}`,
          {
            headers: { project_id: this.projectId },
          },
        )
          .then((res) => res.json())
        if (!datum || datum.error) {
          throw new Error(`No datum found for datum hash: ${datumHash}`);
        }
        return datum.json_value;
      }

}