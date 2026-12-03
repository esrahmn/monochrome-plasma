function db-off --wraps='sudo systemctl stop mariadb' --description 'alias db-off sudo systemctl stop mariadb'
    sudo systemctl stop mariadb $argv
end
