from pathlib import Path
from mkdocs.structure.files import File


def on_files(files, config):
    root = Path(config.config_file_path).parent
    for folder in ("src/rules", "src/optional_rules"):
        for md in sorted((root / folder).glob("*.md")):
            files.append(
                File(
                    path=f"rules/{md.name}",
                    src_dir=str(md.parent),
                    dest_dir=config.site_dir,
                    use_directory_urls=config.use_directory_urls,
                )
            )
    return files
