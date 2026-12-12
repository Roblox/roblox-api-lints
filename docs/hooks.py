from pathlib import Path
from mkdocs.structure.files import File


def on_files(files, config):
    root = Path(config.config_file_path).parent
    for folder in ("src/rules", "src/optional_rules"):
        for md in sorted((root / folder).glob("*/*.md")):
            f = File(
                path=f"rules/{md.name}",
                src_dir=str(md.parent),
                dest_dir=config.site_dir,
                use_directory_urls=config.use_directory_urls,
            )
            f.abs_src_path = str(md)
            files.append(f)
    return files


def on_page_markdown(markdown, page, config, files):
    return markdown.replace("](../../../docs/", "](../")
