"""Representação física decimal do catálogo, independente da precisão de float."""

from __future__ import annotations

from decimal import Decimal


def number_parts(value: int | Decimal) -> tuple[str, int]:
    if isinstance(value, bool) or not isinstance(value, (int, Decimal)):
        raise TypeError("Números do catálogo exigem int ou Decimal dos tokens originais")
    decimal = Decimal(value)
    if not decimal.is_finite():
        raise ValueError("Número não finito")
    if decimal.is_zero():
        return "0", 0
    parts = decimal.as_tuple()
    exponent = parts.exponent
    if not isinstance(exponent, int):
        raise ValueError("Expoente decimal inválido")
    digits = "".join(map(str, parts.digits))
    coefficient = digits.rstrip("0")
    exponent += len(digits) - len(coefficient)
    if len(coefficient) > 1000 or not -10000 <= exponent <= 10000:
        raise ValueError("Número fora da representação do catálogo")
    return ("-" if parts.sign else "") + coefficient, exponent
