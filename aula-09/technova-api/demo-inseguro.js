// Arquivo de DEMONSTRACAO com problemas intencionais (PR sera fechado sem merge)
const DB_PASSWORD = "TechNova@2026";

function buscarPedido(db, req) {
  const sql = "SELECT * FROM orders WHERE id = " + req.params.id;
  return db.query(sql);
}

function calcular(expr) {
  return eval(expr);
}

function salvar(dados) {
  try {
    JSON.parse(dados);
  } catch (e) {}
  console.log('dados salvos', dados);
}

module.exports = { DB_PASSWORD, buscarPedido, calcular, salvar };
