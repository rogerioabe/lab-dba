#!/usr/bin/env bash
# build_html_report.sh - joins the rows of every cluster into one HTML page,
# with filters on the Cluster, Database and Username columns.
# Usage:
#   ./build_html_report.sh "<title>" "<4th column header>" <rows file> > report.html
# Examples:
#   ./build_html_report.sh "Database privileges" "Privileges" privileges_rows.txt > privileges_report.html
#   ./build_html_report.sh "Superuser logins" "Superuser condition" superusers_rows.txt > superusers_report.html
# Only lines that start with <tr> are used (any other output is ignored),
# and repeated lines (same cluster run twice) are dropped.
set -euo pipefail

title="${1:?usage: $0 <title> <4th column header> <rows file>}"
col4="${2:?usage: $0 <title> <4th column header> <rows file>}"
rows_file="${3:?usage: $0 <title> <4th column header> <rows file>}"

rows=$(grep '^<tr>' "$rows_file" | awk '!seen[$0]++' || true)
n_rows=$(printf '%s\n' "$rows" | grep -c '^<tr>' || true)

cat <<EOF
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>${title}</title>
<style>
  body   { font-family: Arial, sans-serif; margin: 24px; color: #222; }
  h1     { font-size: 20px; margin-bottom: 4px; }
  p      { margin: 4px 0 12px; color: #555; }
  .filters { display: flex; gap: 12px; align-items: end; margin-bottom: 12px; flex-wrap: wrap; }
  .filters label { display: flex; flex-direction: column; font-size: 12px; color: #555; gap: 2px; }
  select { min-width: 200px; padding: 4px; }
  button { padding: 5px 10px; }
  table  { border-collapse: collapse; width: 100%; font-size: 13px; }
  th, td { border: 1px solid #ccc; padding: 6px 8px; text-align: left; vertical-align: top; }
  th     { background: #f0f0f0; position: sticky; top: 0; }
  tbody tr:nth-child(even) td { background: #fafafa; }
</style>
</head>
<body>
<h1>${title}</h1>
<p>Generated $(date '+%Y-%m-%d %H:%M') &middot; <span id="count">${n_rows}</span> of ${n_rows} rows shown</p>
<div class="filters">
  <label>Cluster   <select data-col="0"><option value="">(all)</option></select></label>
  <label>Database  <select data-col="1"><option value="">(all)</option></select></label>
  <label>Username  <select data-col="2"><option value="">(all)</option></select></label>
  <button id="reset" type="button">Clear filters</button>
</div>
<table>
<thead><tr><th>Cluster</th><th>Database</th><th>Username</th><th>${col4}</th></tr></thead>
<tbody>
${rows}
</tbody>
</table>
<script>
  const rows = Array.from(document.querySelectorAll('tbody tr'));
  // one line per part: " | " separates the database level and each schema
  rows.forEach(r => { const c = r.cells[3]; if (c) c.innerHTML = c.innerHTML.split(' | ').join('<br>'); });
  const selects = Array.from(document.querySelectorAll('select[data-col]'));
  // fill each filter with the distinct values of its column
  selects.forEach(sel => {
    const col = +sel.dataset.col;
    const values = [...new Set(rows.map(r => r.cells[col].textContent))].sort();
    values.forEach(v => sel.add(new Option(v, v)));
    sel.addEventListener('change', apply);
  });
  function apply() {
    let shown = 0;
    rows.forEach(r => {
      const ok = selects.every(s => !s.value || r.cells[+s.dataset.col].textContent === s.value);
      r.style.display = ok ? '' : 'none';
      if (ok) shown++;
    });
    document.getElementById('count').textContent = shown;
  }
  document.getElementById('reset').addEventListener('click', () => {
    selects.forEach(s => s.value = '');
    apply();
  });
</script>
</body>
</html>
EOF
