-- ============================================================
-- IMAGE_ROM : image 256x240 en 256 couleurs (3-3-2) dans la
-- memoire interne du FPGA (32 blocs RAM, 64 Ko).
--
-- Le contenu est lu dans un fichier texte a la synthese (et a la
-- simulation) : une ligne de 8 bits "RRRVVVBB" par pixel,
-- adresse = ligne * 256 + colonne. Le fichier est produit par
-- fpga/tools/image_vers_rom.py.
--
-- Lecture synchrone (1 clk de latence) : c'est ce qui permet a
-- ISE d'utiliser les blocs RAM.
-- ============================================================
library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;
use STD.TEXTIO.ALL;

entity IMAGE_ROM is
    generic (
        -- chemin relatif au dossier ou tourne l'outil :
        -- fpga/ise pour ISE, sim/ pour ModelSim
        FICHIER : string := "../src/image_rom.txt"
    );
    port (
        clk  : in  STD_LOGIC;
        addr : in  STD_LOGIC_VECTOR(15 downto 0);
        data : out STD_LOGIC_VECTOR(7 downto 0)
    );
end entity IMAGE_ROM;

architecture RTL of IMAGE_ROM is

    type t_rom is array (0 to 65535) of bit_vector(7 downto 0);

    impure function charge_rom (nom : string) return t_rom is
        file f       : text open read_mode is nom;
        variable l   : line;
        variable rom : t_rom;
    begin
        for i in t_rom'range loop
            readline(f, l);
            read(l, rom(i));
        end loop;
        return rom;
    end function;

    constant ROM : t_rom := charge_rom(FICHIER);

    signal data_r : STD_LOGIC_VECTOR(7 downto 0) := (others => '0');

begin

    process (clk)
    begin
        if rising_edge(clk) then
            data_r <= to_stdlogicvector(ROM(to_integer(unsigned(addr))));
        end if;
    end process;

    data <= data_r;

end architecture RTL;
