using Carol.Utils.Render;
using Carol.Utils.Assets;

namespace Carol.Characters {
    public class Npc : Character {
        public string? script { get; set; }

        public Npc(Renderer renderer, string id, string? sprite_path) throws AssetError {
            base(renderer, id, CharacterSpec.resolve(id, sprite_path));
        }
    }
}
