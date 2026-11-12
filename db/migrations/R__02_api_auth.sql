-- Authentication endpoints: POST /rpc/login, GET /rpc/me

CREATE OR REPLACE FUNCTION api.login(email text, password text) RETURNS json
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
    v_user  auth.app_user%ROWTYPE;
    v_emp   hr.employee%ROWTYPE;
    v_ttl   interval;
    v_token text;
BEGIN
    IF coalesce(btrim(login.email), '') = '' OR coalesce(login.password, '') = '' THEN
        RAISE EXCEPTION 'Email and password are required' USING ERRCODE = 'invalid_parameter_value';
    END IF;

    SELECT * INTO v_user
      FROM auth.app_user u
     WHERE u.email = lower(btrim(login.email))::citext;

    IF NOT FOUND OR NOT v_user.is_active
       OR v_user.password_hash <> crypt(login.password, v_user.password_hash) THEN
        RAISE EXCEPTION 'Invalid email or password' USING ERRCODE = 'invalid_password';
    END IF;

    IF v_user.employee_id IS NOT NULL THEN
        SELECT * INTO v_emp FROM hr.employee WHERE id = v_user.employee_id;
    END IF;

    SELECT ttl INTO v_ttl FROM auth.jwt_config;

    v_token := auth.sign_jwt(jsonb_build_object(
        'role',          'payroll_' || v_user.role::text,
        'app_role',      v_user.role,
        'user_id',       v_user.id,
        'email',         v_user.email,
        'employee_id',   v_user.employee_id,
        'department_id', v_emp.department_id,
        'exp',           extract(epoch FROM now() + v_ttl)::bigint
    ));

    UPDATE auth.app_user SET last_login_at = now() WHERE id = v_user.id;

    RETURN json_build_object(
        'token', v_token,
        'user', json_build_object(
            'id',            v_user.id,
            'email',         v_user.email,
            'role',          v_user.role,
            'employee_id',   v_user.employee_id,
            'department_id', v_emp.department_id,
            'name',          coalesce(v_emp.first_name || ' ' || v_emp.last_name, 'Administrator')
        )
    );
END;
$$;

CREATE OR REPLACE FUNCTION api.me() RETURNS json
LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
    SELECT json_build_object(
        'id',            u.id,
        'email',         u.email,
        'role',          u.role,
        'employee_id',   u.employee_id,
        'department_id', e.department_id,
        'department',    d.name,
        'name',          coalesce(e.first_name || ' ' || e.last_name, 'Administrator')
    )
      FROM auth.app_user u
      LEFT JOIN hr.employee e ON e.id = u.employee_id
      LEFT JOIN hr.department d ON d.id = e.department_id
     WHERE u.id = (auth.claims() ->> 'user_id')::integer;
$$;

REVOKE EXECUTE ON FUNCTION api.login(text, text), api.me() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION api.login(text, text) TO web_anon, payroll_employee, payroll_manager, payroll_admin;
GRANT EXECUTE ON FUNCTION api.me() TO payroll_employee, payroll_manager, payroll_admin;
