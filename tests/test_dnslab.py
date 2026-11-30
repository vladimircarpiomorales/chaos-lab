"""Pack dnslab (laboratorio DNS en contenedores): carga, imágenes y orden de preparación. Sin contenedores."""
import pytest

from chaos_lab import engine
from chaos_lab.scenarios import SCENARIO_CATALOG, instantiate_scenario

DNSLAB = [s["id"] for s in SCENARIO_CATALOG if s["id"].startswith("dns-")]


def test_el_pack_carga_sus_escenarios():
    assert {"dns-primario-zonas", "dns-serial-olvidado"} <= set(DNSLAB)


def test_las_dos_imagenes_estan_en_el_motor_sin_respaldo_oficial():
    # sin las claves fijas de la construcción, una imagen oficial no serviría: no hay respaldo
    assert engine.IMAGE_CANDIDATES["dnslab-deb"] == ["localhost/chaos-dnslab-deb:1"]
    assert engine.IMAGE_CANDIDATES["dnslab-rocky"] == ["localhost/chaos-dnslab-rocky:1"]


@pytest.mark.parametrize("sid", DNSLAB)
def test_nodos_y_orden_de_preparacion(sid):
    inst = instantiate_scenario(sid, 1)
    roles = [n["role"] for n in inst["nodes"]]
    assert inst["network_mode"] == "manual"
    for n in inst["nodes"]:
        assert n["distro"] == ("dnslab-rocky" if n["role"] == "ns2" else "dnslab-deb")
        assert {"NET_ADMIN", "NET_RAW"} <= set(n["caps"])
        assert "dnslab-fase" in n["setup_sh"]
    # en la fase >= 2 ns2 espera las zonas de ns1: ns1 tiene que prepararse antes
    if "ns2" in roles:
        assert roles.index("ns1") < roles.index("ns2")
