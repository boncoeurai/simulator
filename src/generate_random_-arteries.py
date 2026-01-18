#!/usr/bin/env python3
import argparse
import random
import re
from pathlib import Path


BRANCH_FRAC_NAMES = ["branch1_frac", "branch2_frac", "branch3_frac"]
DEFAULT_FRAC_MIN = 0.15
DEFAULT_FRAC_MAX = 0.9
DEFAULT_PARAM_RANGES = {}


def parse_param_range(arg):
    if "=" not in arg:
        raise argparse.ArgumentTypeError("Expected name=min,max")
    name, rest = arg.split("=", 1)
    if "," not in rest:
        raise argparse.ArgumentTypeError("Expected name=min,max")
    low_str, high_str = rest.split(",", 1)
    try:
        low = float(low_str)
        high = float(high_str)
    except ValueError as exc:
        raise argparse.ArgumentTypeError(str(exc)) from exc
    if low > high:
        low, high = high, low
    return name.strip(), (low, high)


def format_value(value):
    text = f"{value:.6f}".rstrip("0").rstrip(".")
    return "0" if text == "-0" else text


def replace_param(text, name, value):
    pattern = re.compile(rf"(^\s*{re.escape(name)}\s*=\s*\{{)\s*([^,]+)(,)", re.M)

    def repl(match):
        return f"{match.group(1)} {format_value(value)}{match.group(3)}"

    new_text, count = pattern.subn(repl, text, count=1)
    if count == 0:
        raise ValueError(f"Parameter not found in template: {name}")
    return new_text


def main():
    repo_root = Path(__file__).resolve().parents[1]
    default_template = repo_root / "arteries" / "seed_artery.geo"
    default_out_dir = repo_root / "arteries" / "generated"

    parser = argparse.ArgumentParser(
        description="Generate randomized artery .geo files from a template."
    )
    parser.add_argument("--template", type=Path, default=default_template)
    parser.add_argument("--out-dir", type=Path, default=default_out_dir)
    parser.add_argument("--count", type=int, default=10)
    parser.add_argument("--seed", type=int)
    parser.add_argument("--frac-min", type=float, default=DEFAULT_FRAC_MIN)
    parser.add_argument("--frac-max", type=float, default=DEFAULT_FRAC_MAX)
    parser.add_argument("--no-sort", action="store_true")
    parser.add_argument(
        "--param",
        action="append",
        default=[],
        metavar="NAME=MIN,MAX",
        help="Additional parameter range, e.g. --param r=0.9,1.5",
    )
    args = parser.parse_args()

    if args.count < 1:
        raise SystemExit("count must be >= 1")

    param_ranges = dict(DEFAULT_PARAM_RANGES)
    for item in args.param:
        name, rng = parse_param_range(item)
        param_ranges[name] = rng

    if any(name in BRANCH_FRAC_NAMES for name in param_ranges):
        args.no_sort = True

    rng = random.Random(args.seed)
    template_text = args.template.read_text()
    args.out_dir.mkdir(parents=True, exist_ok=True)

    stem = args.template.stem
    for idx in range(1, args.count + 1):
        new_text = template_text

        if args.no_sort:
            for name in BRANCH_FRAC_NAMES:
                low, high = param_ranges.get(name, (args.frac_min, args.frac_max))
                value = rng.uniform(low, high)
                new_text = replace_param(new_text, name, value)
        else:
            values = sorted(rng.uniform(args.frac_min, args.frac_max) for _ in BRANCH_FRAC_NAMES)
            for name, value in zip(BRANCH_FRAC_NAMES, values):
                new_text = replace_param(new_text, name, value)

        for name, (low, high) in param_ranges.items():
            if name in BRANCH_FRAC_NAMES:
                continue
            value = rng.uniform(low, high)
            new_text = replace_param(new_text, name, value)

        out_path = args.out_dir / f"{stem}_rand_{idx:02d}.geo"
        out_path.write_text(new_text)


if __name__ == "__main__":
    main()
