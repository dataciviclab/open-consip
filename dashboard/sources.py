"""Fonti dati per la dashboard Open CONSIP.

Wrappa lab_connectors.duckdb.queries con @st.cache_data.
"""

from __future__ import annotations

import pandas as pd
import streamlit as st
from lab_connectors.duckdb.queries import (
    load_mart_table as _load_mart_table,
)

PREFIX = "open-consip/"
YEARS_ALL = [2024, 2025, 2026]
YEARS_GARE = [2024, 2025, 2026]
YEARS_CONSUMI = [2024, 2025, 2026]


@st.cache_data(ttl=3600, show_spinner=False)
def load_mart(slug: str, table: str, year: int):
    """Carica un singolo mart table da GCS (cached 1h).
    Ritorna DataFrame vuoto se l'anno non esiste per quel dataset."""
    try:
        return _load_mart_table(slug, table, year, prefix=PREFIX)
    except Exception:
        return pd.DataFrame()


