function db-on --wraps='sudo systemctl start mariadb' --description 'alias db-on sudo systemctl start mariadb'
    sudo systemctl start mariadb $argv
end
